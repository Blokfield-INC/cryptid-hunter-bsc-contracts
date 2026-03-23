import "dotenv/config";
import "@nomicfoundation/hardhat-ethers";

import { defineConfig } from "hardhat/config";

const PRIVATE_KEY = process.env.PRIVATE_KEY;
const BSC_TESTNET_RPC_URL =
  process.env.BSC_TESTNET_RPC_URL ?? process.env.BNB_TESTNET_RPC_URL;
const BSC_RPC_URL = process.env.BSC_RPC_URL ?? process.env.BNB_RPC_URL;

const accounts = PRIVATE_KEY ? [PRIVATE_KEY] : [];

const bscTestnetUrl =
  BSC_TESTNET_RPC_URL ?? "https://data-seed-prebsc-1-s1.binance.org:8545/";

const bscUrl = BSC_RPC_URL ?? "https://bsc-dataseed.binance.org/";

export default defineConfig({
  solidity: {
    version: "0.8.28",
  },
  networks: {
    bscTestnet: {
      type: "http",
      url: bscTestnetUrl,
      chainId: 97,
      accounts,
    },
    bsc: {
      type: "http",
      url: bscUrl,
      chainId: 56,
      accounts,
    },
  },
});
