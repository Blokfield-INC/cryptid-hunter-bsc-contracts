import hre from "hardhat";

function requireEnv(name: string): string {
  const value = process.env[name];
  if (!value) {
    throw new Error(`Missing env var ${name}`);
  }
  return value;
}

async function main() {
  const { ethers } = hre;
  const [deployer] = await ethers.getSigners();

  const rewardToken = requireEnv("REDEEM_REWARD_TOKEN");
  const signer = requireEnv("REDEEM_SIGNER");
  const feeRecipient = requireEnv("REDEEM_FEE_RECIPIENT");

  const minimumWithdraw = process.env.REDEEM_MINIMUM_WITHDRAW ?? "0";
  const withdrawFeeBps = process.env.REDEEM_WITHDRAW_FEE_BPS ?? "0";

  const initialOwner = process.env.INITIAL_OWNER ?? deployer.address;

  if (!ethers.isAddress(rewardToken)) throw new Error("REDEEM_REWARD_TOKEN is not a valid address");
  if (!ethers.isAddress(signer)) throw new Error("REDEEM_SIGNER is not a valid address");
  if (!ethers.isAddress(feeRecipient)) throw new Error("REDEEM_FEE_RECIPIENT is not a valid address");
  if (!ethers.isAddress(initialOwner)) throw new Error("INITIAL_OWNER is not a valid address");

  console.log("Network:", hre.network.name);
  console.log("Deployer:", deployer.address);
  console.log("Initial owner:", initialOwner);
  console.log("Reward token:", rewardToken);
  console.log("Signer:", signer);
  console.log("Fee recipient:", feeRecipient);
  console.log("Minimum withdraw:", minimumWithdraw);
  console.log("Withdraw fee (bps):", withdrawFeeBps);

  const factory = await ethers.getContractFactory("PointRedeemer");
  const contract = await factory.deploy(
    initialOwner,
    rewardToken,
    signer,
    feeRecipient,
    minimumWithdraw,
    withdrawFeeBps
  );
  await contract.waitForDeployment();

  const address = await contract.getAddress();
  const tx = contract.deploymentTransaction();

  console.log("PointRedeemer deployed:", address);
  if (tx) console.log("Deploy tx:", tx.hash);
}

main().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});
