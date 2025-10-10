### Liquid Staking + Off-Chain Voting + Cross-Chain Execution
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
* Scripts (merkletree.js): A suite of off-chain scripts is required to generate snapshots, build Merkle trees, and relay messages between the two chains.

* Deployment Script (deployContracts.s.sol): A Foundry script to deploy and configure all smart contracts across both chains.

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

Output:
```
Ran 2 tests for test/GovernanceRootPublisher.t.sol:GovernanceRootPublisherTest
[PASS] test_Fail_ProposeZeroDuration() (gas: 14912)
[PASS] test_Propose_StateCheck() (gas: 145555)
Suite result: ok. 2 passed; 0 failed; 0 skipped; finished in 7.06ms (2.91ms CPU time)

Ran 4 tests for test/GovernanceExecutor.t.sol:GovernanceExecutorTest
[PASS] test_AuthorizeAndExecute() (gas: 50826)
[PASS] test_Fail_AuthorizeNotOwner() (gas: 14033)
[PASS] test_Fail_ExecuteTwice() (gas: 42953)
[PASS] test_Fail_ExecuteUnauthorized() (gas: 18403)
Suite result: ok. 4 passed; 0 failed; 0 skipped; finished in 7.58ms (4.15ms CPU time)

Ran 4 tests for test/StakingToken.t.sol:StakingTokenTest
[PASS] test_Fail_StakingToken_BurnNotOwner() (gas: 123097)
[PASS] test_Fail_StakingToken_MintNotOwner() (gas: 23973)
[PASS] test_StakingToken_InitialState() (gas: 28266)
[PASS] test_StakingToken_OnlyVaultCanMintAndBurn() (gas: 230102)
Suite result: ok. 4 passed; 0 failed; 0 skipped; finished in 8.39ms (4.47ms CPU time)

Ran 11 tests for test/StakingVault.t.sol:testStakingVault
[PASS] test_AppreciatingLST_WithRewards() (gas: 203346)
[PASS] test_AuthorizeAndExecute() (gas: 49000)
[PASS] test_Fail_ClaimNotOwner() (gas: 234126)
[PASS] test_Fail_DepositZero() (gas: 17743)
[PASS] test_Fail_ExecuteTwice() (gas: 40453)
[PASS] test_Fail_ExecuteUnauthorized() (gas: 18440)
[PASS] test_Fail_ProposeZeroDuration() (gas: 14935)
[PASS] test_FirstDeposit() (gas: 119291)
[PASS] test_InitialState() (gas: 21870)
[PASS] test_Propose_StateCheck() (gas: 145526)
[PASS] test_WithdrawalLifecycle() (gas: 251560)
Suite result: ok. 11 passed; 0 failed; 0 skipped; finished in 8.42ms (3.80ms CPU time)

Ran 4 test suites in 264.35ms (31.44ms CPU time): 21 tests passed, 0 failed, 0 skipped (21 total tests)


```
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
forge script script/deployContracts.s.sol --rpc-url $RPC_URL_CHAIN_A --broadcast --verify
```

For Chain B:
(Note: You would typically comment out the Chain A deployment logic in the script before running this)
```
forge script script/deployContracts.s.sol --rpc-url $RPC_URL_CHAIN_B --broadcast --verify
```
The --broadcast flag will send the transactions to the network, and --verify will attempt to verify the contracts on Etherscan if configured.

# demo script showing end-to-end flow on local Hardhat/Anvil forks.

### This project includes a Makefile that automates the entire setup and demonstration process.

#### Step 1: Installation
First, install all the necessary Foundry and Node.js dependencies.

```
make install
```

* What it does: This command runs forge install to download the required Solidity libraries (like OpenZeppelin) and npm install to download the JavaScript libraries (like ethers.js).

Step 2: Running the Anvil Networks

```
make start 
```

This command start Two local blockchains (anvil) are started in the background:

Chain A (Stake Chain) on http://127.0.0.1:8545

Chain B (Verify Chain) on http://127.0.0.1:9545


Step 3 : Depoly the Contracts 

```
make deploy 
```
 The smart contracts are deployed to both chains using the deployContracts.s.sol script.

 Step 4 
Update the smart contract  address to MakeFile and script/markletree.js
 
Step 5 : Start the demo
```
make demo 

```

This command will run These functionalities

* [STEP 1] Start Relayer: The run-relayer script is started in the background. This bot listens for on-chain events and relays messages between the two chains.

* [STEP 3] Mint Assets: The script calls the mint function on the MockERC20 contract to give the designated VOTER_ADDRESS some tokens to participate in governance.

* [STEP 4] Deposit Assets: The voter first approves the StakingVault to spend their assets and then calls deposit. This action gives the user voting power for the upcoming proposal.

* [STEP 5] Create Proposal:

    *    The script calculates a REAL Merkle root for the current set of voters using generate-merkle-root.
    * It then creates a proposal on Chain A by calling the propose function with this real Merkle root and a predefined action hash.
    * The relayer detects this and initializes the proposal on Chain B.

*   [STEP 6] Cast Vote: The sign-and-cast-vote script is run. It generates a valid EIP-712 signature for a "for" vote and submits it, along with a Merkle proof, to the VoteVerifier contract on Chain B.

* [STEP 7 & 9] Authorize and Execute:

    * The relayer detects that the proposal has passed on Chain B and calls authorizeProposal on Chain A.
    * Finally, the script calls the execute function on Chain A, which successfully runs the action defined in the proposal



#### Note: I have added the logs of this demo in output-log.txt

