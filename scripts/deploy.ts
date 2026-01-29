import { network } from "hardhat";

const { ethers } = await network.connect();


async function main() {
   const [signer] = await ethers.getSigners();
   console.log("Crowdfunding deployed to:", signer.address);
   console.log("Crowdfunding balance:",  ethers.formatEther(await ethers.provider.getBalance(signer.address)));

   const CrowdfundingFactory = await ethers.deployContract("CrowdfundingFactory");


   await CrowdfundingFactory.waitForDeployment();

   const address = await CrowdfundingFactory.getAddress();

   console.log("Crowdfunding 合约部署地址 :", address);
   return address
}


main().then((address) => {
    console.log("部署完成", address);
    process.exit(0);
}).catch((error) => {
    console.error(error);
    process.exit(1);
});