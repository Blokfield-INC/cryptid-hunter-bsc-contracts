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

  const token = requireEnv("CHECKOUT_PAYMENT_TOKEN");
  const treasury = requireEnv("CHECKOUT_TREASURY");
  const signer = requireEnv("CHECKOUT_SIGNER");

  const initialOwner = process.env.INITIAL_OWNER ?? deployer.address;

  if (!ethers.isAddress(token)) throw new Error("CHECKOUT_PAYMENT_TOKEN is not a valid address");
  if (!ethers.isAddress(treasury)) throw new Error("CHECKOUT_TREASURY is not a valid address");
  if (!ethers.isAddress(signer)) throw new Error("CHECKOUT_SIGNER is not a valid address");
  if (!ethers.isAddress(initialOwner)) throw new Error("INITIAL_OWNER is not a valid address");

  console.log("Network:", hre.network.name);
  console.log("Deployer:", deployer.address);
  console.log("Initial owner:", initialOwner);
  console.log("Payment token:", token);
  console.log("Treasury:", treasury);
  console.log("Signer:", signer);

  const factory = await ethers.getContractFactory("ProductCheckout");
  const contract = await factory.deploy(initialOwner, token, treasury, signer);
  await contract.waitForDeployment();

  const address = await contract.getAddress();
  const tx = contract.deploymentTransaction();

  console.log("ProductCheckout deployed:", address);
  if (tx) console.log("Deploy tx:", tx.hash);
}

main().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});
