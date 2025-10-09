### Liquid Staking & Cross-Chain Governance
  This project implements a sophisticated, multi-component protocol spanning two EVM chains. It features a liquid staking vault with a shares-based model and a unique cross-chain governance system that leverages off-chain EIP-712 signatures and on-chain Merkle proof verification.

#### Architectural Overview
  The system is designed with a two-chain architecture to optimize for security and cost. High-value operations occur on Chain A, while computationally intensive but lower-value tasks are offloaded to Chain B.

#### Core Components
##### Chain A (Stake & Execution Chain)
* StakingVault.sol: The core of the protocol. It manages asset deposits, mints StakingToken (LST) shares, and handles the time-locked withdrawal process via WithdrawalNFTs.

* GovernanceRootPublisher.sol: Initiates governance proposals by snapshotting the LST exchange rate and freezing the Merkle root of voter powers on-chain.

* GovernanceExecutor.sol: Executes the final outcome of successful proposals. It is the only contract with the authority to perform administrative actions.

* StakingToken.sol: An ERC-20 token representing a user's share in the staking vault. Its value appreciates as rewards are added to the vault.

* WithdrawalNFT.sol: An ERC-721 token that represents a user's claim on assets during the unbonding period.

#### Chain B (Verification Chain)
VoteVerifier.sol: A gas-efficient contract designed to verify EIP-712 signatures and Merkle proofs for off-chain votes. It tallies votes and, upon success, emits an event for a relayer to pick up.

#### Off-Chain Services
* Scripts (scripts.js): A suite of off-chain scripts is required to generate snapshots, build Merkle trees, and relay messages between the two chains.

* Deployment Script (Deploy.s.sol): A Foundry script to deploy and configure all smart contracts across both chains.

### The Governance Flow
The governance process is designed to be secure and decentralized, minimizing reliance on any single party and reducing costs for voters.

* Propose (Chain A): A proposal is initiated by calling propose on the GovernanceRootPublisher, which freezes the powerMerkleRoot and actionDataHash.

* Snapshot (Off-Chain): Off-chain services use the snapshot block from the proposal to calculate each user's voting power based on their ASSET and StakingToken holdings.

* Vote (Off-Chain): Users sign EIP-712 messages with their vote, which requires no gas.

* Verify (Chain B): Anyone can submit the signed votes and a Merkle proof to the VoteVerifier contract. The contract validates the vote and updates the tally.

* Relay (Off-Chain): When a proposal passes on Chain B, an off-chain relayer detects the ProposalPassed event.

* Authorize & Execute (Chain A): The relayer calls authorizeProposal on the GovernanceExecutor on Chain A. Once authorized, anyone can call execute to enact the proposal.

### Getting Started
#### Prerequisites
* Foundry: You must have the Foundry toolchain installed.

* Node.js: Required for running off-chain scripts (not provided here, but essential for a full system).

#### Installation
##### Clone the repository:
```
git clone <YOUR_REPO_URL>
cd <YOUR_REPO_DIRECTORY>
```
##### Install the required libraries:
```
forge install
```
##### Running Tests
To run the complete test suite for all contracts, use the following command:
```
forge test -vvv
```
The -vvv flag provides detailed output for each test case.

##### Deployment
The project includes a robust deployment script.

Set Up Environment Variables: Create a .env file in the root of the project and add your deployer's private key and the RPC URL for the target network.
```
PRIVATE_KEY=0x...
# For Chain A deployment
RPC_URL_CHAIN_A=https://your_chain_a_rpc_url.com
```
# For Chain B deployment
```
RPC_URL_CHAIN_B=https://your_chain_b_rpc_url.com
```
Run the Deployment Script:
You will need to run the script twice, once for each chain.

For Chain A:
```
forge script script/Deploy.s.sol:DeployScript --rpc-url $RPC_URL_CHAIN_A --broadcast --verify
```
For Chain B:
(Note: You would typically comment out the Chain A deployment logic in the script before running this)
```
forge script script/Deploy.s.sol:DeployScript --rpc-url $RPC_URL_CHAIN_B --broadcast --verify
```
The --broadcast flag will send the transactions to the network, and --verify will attempt to verify the contracts on Etherscan if configured.
