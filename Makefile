# Makefile for the Senior EVM Challenge Demo

# =================================================================================================
# VARIABLES
# =================================================================================================
PRIVATE_KEY_0 = 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 # Anvil #0
PRIVATE_KEY_1 = 0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d # Anvil #1
VOTER_ADDRESS = 0x70997970C51812dc3A010C7d01b50e0d17dc79C8 # Anvil #1

PUBLISHER_ADDR=0xb9bEECD1A582768711dE1EE7B0A1d582D9d72a6C
VAULT_ADDR=0x2a810409872AfC346F9B5b26571Fd6eC42EA4849
ASSET_ADDR=0x38a024C0b412B9d1db8BC398140D00F5Af3093D4
EXECUTOR_ADDR=0x8A93d247134d91e0de6f96547cB0204e5BE8e5D8
VERIFIER_ADDR=0xDC11f7E700A4c898AE5CAddB1082cFfa76512aDD
TARGET_ADDR=0x49fd2BE640DB2910c2fAb69bB8531Ab6E76127ff

CHAIN_A_RPC = http://127.0.0.1:8545
CHAIN_B_RPC = http://127.0.0.1:9545

# =================================================================================================
# CORE COMMANDS
# =================================================================================================
.PHONY: all install start stop deploy demo clean

all:
	@echo "Usage:"
	@echo "  make install         - Install dependencies (Foundry & Node.js)"
	@echo "  make start           - Start local Anvil chains"
	@echo "  make deploy          - Deploy contracts to local chains"
	@echo "  make demo            - Run the full end-to-end governance demo"
	@echo "  make stop            - Stop background processes"
	@echo "  make clean           - Stop processes and remove build artifacts"

install:
	@echo " Installing Foundry dependencies..."
	@forge install
	@echo "\n Installing Node.js dependencies..."
	@npm install

start:
	@echo "Starting local chain for Chain A on port 8545..."
	@anvil --port 8545 > .anvil-a.log 2>&1 & echo $$! > .anvil-a.pid
	@echo "Starting local chain for Chain B on port 9545..."
	@anvil --port 9545 > .anvil-b.log 2>&1 & echo $$! > .anvil-b.pid
	@sleep 2
	@echo "Chains are running."

deploy:
	@echo "\n Deploying contracts to local chains..."
	@forge script script/deployContracts.s.sol --rpc-url $(CHAIN_A_RPC) --broadcast > .deploy-a.log
	@forge script script/deployContracts.s.sol --rpc-url $(CHAIN_B_RPC) --broadcast > .deploy-b.log
	@echo "\n Deployed contracts. Addresses captured."

demo:
	@echo "\n\n--- RUNNING FULL DEMO ---"
	@sleep 2

	# Dynamically capture deployed contract addresses
	@export PUBLISHER_ADDR=0x70e0bA845a1A0F2DA3359C97E0285013525FFC49
	@export VAULT_ADDR=0x998abeb3E57409262aE5b751f60747921B33613E
	@export ASSET_ADDR=0x851356ae760d987E095750cCeb3bC6014560891C
	@export EXECUTOR_ADDR=0x4826533B4897376654Bb4d4AD88B7faFD0C98528
	@export VERIFIER_ADDR=0x1613beB3B2C4f22Ee086B2b38C1476A3cE7f78E8

	# 1. Start the relayer in the background
	@echo "\n[STEP 1] Starting the cross-chain relayer..."
	@node script/markletree.js run-relayer > .relayer.log 2>&1 & echo $$! > .relayer.pid
	@sleep 2

# 	# 2. Deploy a MockTarget contract for the governance action
# 	@echo "\n[STEP 2] Deploying MockTarget for the governance action..."
# 	@export TARGET_ADDR=$$(forge create --rpc-url $(CHAIN_A_RPC) --private-key $(PRIVATE_KEY_0) test/GovernanceExecutor.t.sol:MockTarget --broadcast | grep "Deployed to:" | awk '{print $$3}'); \
# 	echo "  > MockTarget deployed to: $$TARGET_ADDR"; \
# 	sleep 2; \
# 	\
	# 3. Give voter account some mock assets
	@echo "\n[STEP 3] Minting mock assets for the voter..." ; \
	cast send ${ASSET_ADDR} "mint(address,uint256)" $(VOTER_ADDRESS) 1000e18 --rpc-url $(CHAIN_A_RPC) --private-key $(PRIVATE_KEY_0); \
	sleep 2; \
	\
	# 4. Voter approves vault and deposits assets
	@echo "\n[STEP 4] Voter approving and depositing assets on Chain A..."; \
	cast send ${ASSET_ADDR} "approve(address,uint256)" ${VAULT_ADDR} 1000e18 --rpc-url $(CHAIN_A_RPC) --private-key $(PRIVATE_KEY_1); \
	sleep 2; \
	cast send ${VAULT_ADDR} "deposit(uint256,address)" 10e18 $(VOTER_ADDRESS) --rpc-url $(CHAIN_A_RPC) --private-key $(PRIVATE_KEY_1); \
	sleep 2; \
	\


	# 5. Define the proposal action and calculate its hash and create the proposal
	@echo "\n[STEP 5] Calculating action hash for the proposal and create the proposal ..."; \
	TARGET_VALUE=0; \
	TARGET_DATA=$$(cast calldata "executeWithValue(string)" "hello governance 1"); \
	ACTION_DATA_HASH=$$(node script/markletree.js calculate-hash ${TARGET_ADDR} $$TARGET_VALUE $$TARGET_DATA); \
	echo "  > Action Hash: $$ACTION_DATA_HASH"; \
	MERKLE_ROOT=$$(node script/markletree.js generate-merkle-root $$ACTION_DATA_HASH); \
	echo "Waiting for relayer to initialize proposal on Chain B..."; \
	sleep 5; \


	# 6. Sign and cast a vote in favor of the proposal
	@echo "\n[STEP 6] Signing and casting a vote in favor of the proposal..."; \
	node script/markletree.js sign-and-cast-vote true; \
	echo "Waiting for relayer to process the vote..."; \
	sleep 10; \
	\

	# 7. Check proposal state on Chain A and authorize execution if passed
	@echo "\n[STEP 7] Checking proposal state on Chain A..."; \
TARGET_VALUE=0; \
	TARGET_DATA=$$(cast calldata "executeWithValue(string)" "hello governance"); \
	ACTION_DATA_HASH=$$(node script/markletree.js calculate-hash ${TARGET_ADDR} $$TARGET_VALUE $$TARGET_DATA); \
	cast send ${EXECUTOR_ADDR} "authorizeProposal(bytes32)" $$ACTION_DATA_HASH --rpc-url $(CHAIN_A_RPC) --private-key $(PRIVATE_KEY_0); \
	sleep 2; \
	\


	# 7. Execute the proposal on Chain A
	echo "\n[STEP 9] Executing the passed proposal on Chain A..."; \
	TARGET_VALUE=0; \
	TARGET_DATA=$$(cast calldata "executeWithValue(string)" "hello governance"); \
	ACTION_DATA_HASH=$$(node script/markletree.js calculate-hash ${TARGET_ADDR} $$TARGET_VALUE $$TARGET_DATA); \
	cast send ${EXECUTOR_ADDR} "execute(address,uint256,bytes)" ${TARGET_ADDR} $$TARGET_VALUE $$TARGET_DATA --rpc-url $(CHAIN_A_RPC) --private-key $(PRIVATE_KEY_0); \
	sleep 2; \
	\

	@echo "\n\n--- DEMO COMPLETE ---"
	@make stop

stop:
	@echo "Stopping background processes..."
	-@if [ -f .anvil-a.pid ]; then kill $$(cat .anvil-a.pid); fi
	-@if [ -f .anvil-b.pid ]; then kill $$(cat .anvil-b.pid); fi
	-@if [ -f .relayer.pid ]; then kill $$(cat .relayer.pid); fi
	@rm -f .*.pid

clean: stop
	@echo "Cleaning up artifacts..."
	@rm -rf cache/ out/ broadcast/
	@rm -f .*.log proposal_*.json
	@echo "Cleanup complete."

