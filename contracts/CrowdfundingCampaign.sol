// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

/**
  * @title  众筹活动合约
  * @author 
 * @notice 
 *  本合约管理单个众筹活动的完整生命周期，状态流转如下：
 *  准备中(Preparing) -> 进行中(Active) -> 成功(Success)/失败(Failed) -> 已关闭(Closed)/已退款(Refunded)
 */
contract CrowdfundingCampaign { 
    //@dev 枚举类型：定义众筹活动所有可能的状态
    enum State {
        Preparing, // 准备中
        Active, // 进行中
        Success, // 成功
        Failed, // 失败
        Closed // 已关闭
    }


    State public state; // 当前众筹活动状态

    address public immutable owner; // 众筹活动创建者地址（部署后不可变）
    
    string public name; // 众筹活动名称

    uint public immutable goal; // 众筹活动目标金额(单位 wei， 部署后不可变)

    uint public immutable deadline; // 众筹活动截止时间戳（部署后不可变）

    uint256 public totalRaised; // 已筹集金额总数

    mapping(address => uint256) public contributions; // 记录每个地址的捐款金额
    mapping(address => bool) public refunded; // 记录每个地址是否已退款
    mapping(address => bool) public claimed;    // 众筹成功时，记录每个地址是否已提取众筹金额

    address[] public contributors; // 记录所有捐款者地址


     event StateChange(State oldState, State newState); // 状态变更事件
     event Contribution(address indexed contributor, uint256 amount); // 捐款事件
     event Withdraw(address indexed owner, uint256 amount);   // 提现事件
     event Refund(address indexed contributor, uint256 amount);    // 退款事件

     
     // 修饰符定义：只有合约创建者才能调用
     modifier onlyOwner() {
        require(msg.sender == owner, "CrowdfundingCampaign: not owner.");
        _;
    }

    //  状态检查修饰符：确保活动处于指定状态
    modifier inState(State _state) {
        require(state == _state, "CrowdfundingCampaign: invalid state.");
        _;
    }

    // 时间检查修饰符：确保活动未过期
    modifier notExpired() {
        require(block.timestamp < deadline, "CrowdfundingCampaign: expired.");
        _;
    }


    constructor(address _owner,
        string memory _name,
        uint256 _goal,
        uint256 _durationInDays) { 
      // 验证创建者地址不能为零地址
        require(_owner != address(0), "CrowdfundingCampaign: invalid owner");
        // 验证活动名称不能为空
        require(bytes(_name).length > 0, "CrowdfundingCampaign: name cannot be empty");
        // 验证目标金额必须大于0
        require(_goal > 0, "CrowdfundingCampaign: goal must be positive");
        // 验证持续时间必须在1-90天之间
        require(_durationInDays > 0 && _durationInDays <= 90,"CrowdfundingCampaign: invalid duration");


        // 设置创建者
        owner = _owner; 
        // 设置活动名称
        name = _name;
        // 设置目标金额
        goal = _goal;
        // 设置截止时间
        deadline = block.timestamp + _durationInDays * 1 days;
        // 初始状态为准备中
        state = State.Preparing;
    }


    // 启动众筹活动，只有创建者可调用，且活动必须处于准备中状态
    function start() external onlyOwner inState(State.Preparing) {
        // 更新状态为进行中
        state = State.Active;
        // 触发状态变更事件
        emit StateChange(State.Preparing, State.Active);
    }



   /**
     * @dev 贡献资金函数
     * @notice 用户可以多次贡献资金
     * @notice 如果达到目标金额，状态会自动变更为成功
     * @notice 只能在活动进行中且未过期时调用
     */
    function contribute() external payable inState(State.Active) notExpired {
        // 验证贡献金额必须大于0
        require(msg.value > 0, "CrowdfundingCampaign: contribution must be positive");

        // 追踪新贡献者：如果是首次贡献，将其添加到贡献者数组
        if (contributions[msg.sender] == 0) {
            contributors.push(msg.sender);
        }
        

        // 更新贡献记录：累加该贡献者的总贡献金额
        contributions[msg.sender] += msg.value;
        // 更新总筹集金额
        totalRaised += msg.value;

        // 触发贡献事件
        emit Contribution(msg.sender, msg.value);

        // 自动状态转换：如果达到目标金额，将状态变更为成功
        if (totalRaised >= goal) {
            state = State.Success;
            emit StateChange(State.Active, State.Success);
        }
    }




     /**
     * @dev 完成活动函数
     * @notice 在截止时间后调用，根据是否达到目标确定最终状态（成功或失败）
     * @notice 只能在活动进行中状态时调用
     */
    function finalize() external inState(State.Active) {
        // 确保活动已过截止时间
        require(block.timestamp >= deadline, "CrowdfundingCampaign: not yet expired");

        State oldState = state;

        // 根据筹集金额决定最终状态 
        if (totalRaised >= goal) {
             // 达到目标，状态变更为成功
            state = State.Success;
        } else {
             // 未达到目标，状态变更为失败
            state = State.Failed;
        }

          // 触发状态变更事件
        emit StateChange(oldState, State.Failed);
    }



    /**
     * @dev 提现函数
     * @notice 提现时，根据活动状态不同，有不同的处理逻辑
     * 
     */
    function  withdraw() external onlyOwner inState(State.Success) { 
        // 将状态变更为已关闭
        state = State.Closed;

        // 提现逻辑：根据活动状态不同，处理不同逻辑 获取合约当前余额
        uint256 amount = address(this).balance;
        // 将资金转移到创建者地址
        (bool success,) = owner.call{value: amount}("");
         // 验证转账是否成功
        require(success, "withdrawal failed.");


        // 触发提现事件
        emit Withdraw(owner, amount);
        // 触发状态变更事件
        emit StateChange(State.Success, State.Closed);
    } 



    /**
     * @dev 退款函数
     * @notice 只有在众筹失败后，贡献者才能调用此函数领取退款
     */
    function refund() external inState(State.Failed) { 
         // 获取调用者的贡献金额
        uint256 amount = contributions[msg.sender];

        // 验证贡献金额必须大于0
        require(amount > 0, "CrowdfundingCampaign: no contribution to refund");

        //防止重入攻击：先清零贡献记录
        contributions[msg.sender] = 0;

        // 将退款金额退回给贡献者
        (bool success,) = msg.sender.call{value: amount}("");
         // 验证退款是否成功
        require(success, "CrowdfundingCampaign: refund failed.");
        // 触发退款事件
        emit Refund(msg.sender, amount);
    }


    //获取所有贡献者地址
    function getContributors() external view returns (address[] memory) {
        return contributors;
    }



    //获取贡献者总数
    function getContributorCount() external view returns (uint256) {
        return contributors.length;
    }



    /**
     * @dev 检查活动是否正在进行中
     * @return 如果活动处于进行中状态则返回true，否则返回false
     */
    function isActive() external view returns (bool) {
        return state == State.Active;
    }


   
   
   /**
     * @dev 获取活动进度百分比
     * @return 进度百分比（0-100）
     * @notice 如果目标为0则返回0，如果超过100则返回100
     */
    function getProgress() external view returns (uint256) {
        if (goal == 0) {
            return 0;
        }

        
        // 计算进度百分比：已筹集金额 * 100 / 目标金额
        uint256 progress = (totalRaised * 100) / goal;
        // 如果超过100%，则返回100
        return progress > 100 ? 100 : progress;
    }


}