# Cryptid Hunter — BNB Chain (BSC) Smart Contracts

This repository contains the Cryptid Hunter on-chain contracts intended for deployment on **BNB Chain**, specifically **BNB Smart Chain (BSC)**.

BNB Chain intent signals:
- Network configuration targets BSC mainnet/testnet (chain IDs **56** and **97**).
- Deployment scripts are provided for BSC mainnet and BSC testnet.

## Contracts

- `ProductCheckout` ([contracts/checkout.sol](contracts/checkout.sol))
	- Accepts ERC-20 payments for off-chain priced products using EIP-712 signed quotes.
- `PointRedeemer` ([contracts/redeem.sol](contracts/redeem.sol))
	- Redeems points into an ERC-20 reward token using EIP-712 signed claims.

## BSC Mainnet Deployments

- ProductCheckout (Checkout): https://bscscan.com/address/0xFC5619A9d58c51b536cDdE9729cc908BC00bf6C6
- PointRedeemer (Redeem): https://bscscan.com/address/0xEbCC2565d9ae3f6DED1a4eb1641Ad83e9FA0776b

## Setup

1) Install deps:

`npm install`

2) Create a `.env` file (recommended: start from `.env.example`):

`cp .env.example .env`

```
PRIVATE_KEY=0x...
BNB_TESTNET_RPC_URL=https://...
BNB_RPC_URL=https://...

# ProductCheckout
CHECKOUT_PAYMENT_TOKEN=0x...
CHECKOUT_TREASURY=0x...
CHECKOUT_SIGNER=0x...

# PointRedeemer
REDEEM_REWARD_TOKEN=0x...
REDEEM_SIGNER=0x...
REDEEM_FEE_RECIPIENT=0x...
REDEEM_MINIMUM_WITHDRAW=0
REDEEM_WITHDRAW_FEE_BPS=0

# Optional (defaults to deployer)
# INITIAL_OWNER=0x...
```

## Scripts

- Compile: `npm run compile`
- Deploy to BSC testnet:
	- Checkout: `npm run deploy:checkout:testnet`
	- Redeemer: `npm run deploy:redeemer:testnet`
- Deploy to BSC mainnet:
	- Checkout: `npm run deploy:checkout:mainnet`
	- Redeemer: `npm run deploy:redeemer:mainnet`
