// Off-Chain Scripts for Governance and Relaying
// Includes: Snapshot Generation, Merkle Tree Building, Vote Signing, and Cross-Chain Relaying

const { ethers } = require("ethers");
const { MerkleTree } = require("merkletreejs");
const keccak256 = require("keccak256");
const fs = require("fs");

// =================================================================================================
// CONFIGURATION
// These are placeholders and will be updated by the Makefile dynamically.
// =================================================================================================
const CONFIG = {
    chainA: {
        rpcUrl: "http://127.0.0.1:8545",
        privateKey: "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80", // Anvil #0
        contracts: {
            asset: process.env.ASSET_ADDR || "0x38a024C0b412B9d1db8BC398140D00F5Af3093D4",
            stakingToken: process.env.STAKING_TOKEN_ADDR || "0x5fc748f1FEb28d7b76fa1c6B07D8ba2d5535177c",
            publisher: process.env.PUBLISHER_ADDR || "0xb9bEECD1A582768711dE1EE7B0A1d582D9d72a6C",
            executor: process.env.EXECUTOR_ADDR || "0x8A93d247134d91e0de6f96547cB0204e5BE8e5D8",
            vault: process.env.VAULT_ADDR || "0x2a810409872AfC346F9B5b26571Fd6eC42EA4849",
        },
    },
    chainB: {
        rpcUrl: "http://127.0.0.1:9545",
        privateKey: "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80", // Anvil #0
        contracts: {
            verifier: process.env.VERIFIER_ADDR || "0xDC11f7E700A4c898AE5CAddB1082cFfa76512aDD",
        },
    },
};

// =================================================================================================
// UTILITY FUNCTIONS
// =================================================================================================

async function getBalancesAtBlock(tokenContract, snapshotBlock) {
    const balances = new Map();
    const transferFilter = await tokenContract.filters.Transfer();
    const events = await tokenContract.queryFilter(transferFilter, 0, snapshotBlock);

    for (const event of events) {
        const { from, to, value } = event.args;
        if (!balances.has(from)) balances.set(from, 0n);
        if (!balances.has(to)) balances.set(to, 0n);
        if (from !== ethers.ZeroAddress) balances.set(from, balances.get(from) - value);
        if (to !== ethers.ZeroAddress) balances.set(to, balances.get(to) + value);
    }
    return balances;
}

// =================================================================================================
// SCRIPT: GENERATE MERKLE ROOT
// =================================================================================================

async function generateAndOutputMerkleRoot(actionDataHash) {
    if (!CONFIG.chainA.contracts.asset || !CONFIG.chainA.contracts.stakingToken || !CONFIG.chainA.contracts.vault) {
        console.error("Error: Contract address environment variables are not set.");
        process.exit(1);
    }

    const providerA = new ethers.JsonRpcProvider(CONFIG.chainA.rpcUrl);
    
    // 1. Get snapshot data at the latest block
    const snapshotBlock = await providerA.getBlockNumber();
    console.error(`--- Generating Merkle Root based on snapshot at block ${snapshotBlock} ---`);

    const vault = new ethers.Contract(CONFIG.chainA.contracts.vault, require("../out/IStakingVault.sol/IStakingVault.json").abi, providerA);
    const exchangeRate = await vault.exchangeRate({ blockTag: snapshotBlock });

    // 2. Calculate voting powers
    const asset = new ethers.Contract(CONFIG.chainA.contracts.asset, require("../out/ERC20.sol/ERC20.json").abi, providerA);
    const stakingToken = new ethers.Contract(CONFIG.chainA.contracts.stakingToken, require("../out/StakingToken.sol/StakingToken.json").abi, providerA);
    
    const assetBalances = await getBalancesAtBlock(asset, snapshotBlock);
    const lstBalances = await getBalancesAtBlock(stakingToken, snapshotBlock);
    
    const allHolders = new Set([...assetBalances.keys(), ...lstBalances.keys()]);
    const votingPowers = [];

    for (const holder of allHolders) {
        if (holder === ethers.ZeroAddress) continue;
        const assetBalance = assetBalances.get(holder) || 0n;
        const lstBalance = lstBalances.get(holder) || 0n;
        const power = assetBalance + (lstBalance * exchangeRate) / 10n**18n;

        if (power > 0n) {
            votingPowers.push({ address: holder, power: power.toString() });
        }
    }
    
    // 3. Build the Merkle Tree
    if (votingPowers.length === 0) {
        console.error("Warning: No voters with power > 0 found. Using empty root.");
        // Output a deterministic hash for an empty set of voters
        console.log(ethers.keccak256(ethers.toUtf8Bytes("EMPTY")));
        return;
    }

    const leaves = votingPowers.map(v => 
        ethers.solidityPackedKeccak256(["address", "uint256"], [v.address, v.power])
    );
    const tree = new MerkleTree(leaves, keccak256, { sortPairs: true });
    const root = tree.getHexRoot();
    const userWallet = new ethers.Wallet(CONFIG.chainA.privateKey, providerA);
    const userAddress = userWallet.address;
    const publisher  = new ethers.Contract(CONFIG.chainA.contracts.publisher, require("../out/GovernanceRootPublisher.sol/GovernanceRootPublisher.json").abi, userWallet);
    await publisher.propose(root, actionDataHash, 86400).then(tx => {
        console.error(`Propose transaction sent. Tx: ${tx.hash}`);
        // generateMerkleRootForProposal(15);
    }).catch(err => {
        console.error("Error proposing Merkle root on-chain:", err.reason || err);
    });
    console.error(`Generated root ${root} for ${votingPowers.length} voters.`);

    const proposalId = await publisher.getLatestProposalId();
    console.error(`  > Proposed on-chain with Proposal ID: ${proposalId}`);

    // 4. Output proofs to a file for use in voting

    const response = await generateMerkleRootForProposal(proposalId);
}



async function generateMerkleRootForProposal(proposalId) {
    console.log(`--- Validating and Generating Merkle Proof for Proposal ${proposalId} ---`);
    const providerA = new ethers.JsonRpcProvider(CONFIG.chainA.rpcUrl);
    const providerB = new ethers.JsonRpcProvider(CONFIG.chainB.rpcUrl);
    
    const publisher = new ethers.Contract(CONFIG.chainA.contracts.publisher, require("../out/IGovernanceRootPublisher.sol/IGovernanceRootPublisher.json").abi, providerA);
    const verifier = new ethers.Contract(CONFIG.chainB.contracts.verifier, require("../out/VoteVerifier.sol/VoteVerifier.json").abi, providerB);

    // 1. Fetch proposal data
    const proposal = await publisher.proposals(proposalId);
    if (proposal.snapshotBlock === 0n) throw new Error(`Proposal ${proposalId} not found.`);
    const { snapshotBlock, snapshotExchangeRate } = proposal;

    // 2. Calculate voting powers
    const asset = new ethers.Contract(CONFIG.chainA.contracts.asset, require("../out/ERC20.sol/ERC20.json").abi, providerA);
    const stakingToken = new ethers.Contract(CONFIG.chainA.contracts.stakingToken, require("../out/StakingToken.sol/StakingToken.json").abi, providerA);
    
    const assetBalances = await getBalancesAtBlock(asset, snapshotBlock);
    const lstBalances = await getBalancesAtBlock(stakingToken, snapshotBlock);

    const allHolders = new Set([...assetBalances.keys(), ...lstBalances.keys()]);
    const votingPowers = [];

    for (const holder of allHolders) {
        if (holder === ethers.ZeroAddress) continue;
        const assetBalance = assetBalances.get(holder) || 0n;
        const lstBalance = lstBalances.get(holder) || 0n;
        const power = assetBalance + (lstBalance * snapshotExchangeRate) / 10n**18n;
        if (power > 0n) {
            votingPowers.push({ address: holder, power: power.toString() });
        }
    }
    
    if (votingPowers.length === 0) {
        console.warn("No voters with power > 0 found. Creating an empty proofs file.");
        fs.writeFileSync(`proposal_${proposalId}_proofs.json`, JSON.stringify({}, null, 2));
        return;
    }

    // 3. VALIDATION STEP: Compare Off-Chain vs On-Chain Hashes
    console.log(`\nFound ${votingPowers.length} voters. Validating leaf hashes against on-chain logic...`);
    let allHashesMatch = true;
    for (const voter of votingPowers) {
        const offchainHash = ethers.solidityPackedKeccak256(["address", "uint256"], [voter.address, voter.power]);
        const onchainHash = await verifier.getLeafHash(voter.address, voter.power);
        if (offchainHash !== onchainHash) {
            console.error(`  ❌ [MISMATCH] for voter ${voter.address}`);
            console.error(`     - Off-Chain Hash: ${offchainHash}`);
            console.error(`     - On-Chain Hash:  ${onchainHash}`);
            allHashesMatch = false;
        }
    }

    if (!allHashesMatch) {
        console.error("\nERROR: One or more leaf hashes do not match the on-chain logic. Merkle proof would be invalid. Aborting.");
        process.exit(1);
    }
    console.log("  ✅ All leaf hashes match the on-chain logic perfectly.");

    // 4. GENERATION STEP: Build the Merkle Tree and Proofs
    console.log("\nGenerating Merkle tree and proofs...");
    const leaves = votingPowers.map(v => ethers.solidityPackedKeccak256(["address", "uint256"], [v.address, v.power]));
    const tree = new MerkleTree(leaves, keccak256, { sortPairs: true });
    const root = tree.getHexRoot();

    console.log(`  > Merkle Root: ${root}`);

    const proofs = {};
    for (const voter of votingPowers) {
        const leaf = ethers.solidityPackedKeccak256(["address", "uint256"], [voter.address, voter.power]);
        proofs[voter.address] = { power: voter.power, proof: tree.getHexProof(leaf) };
    }
    
    const proofsFile = `proposals/proposal_${proposalId}_proofs.json`;
    fs.writeFileSync(proofsFile, JSON.stringify(proofs, null, 2));
    console.log(`  > Proofs for ${Object.keys(proofs).length} voters saved to ${proofsFile}`);
    console.log("\n--- Merkle Proof Generation Complete ---");
}

// =================================================================================================
// SCRIPT: RELAYER BOT
// =================================================================================================
async function runRelayer() {
    console.log("--- Starting Cross-Chain Relayer Bot ---");
    const providerA = new ethers.JsonRpcProvider(CONFIG.chainA.rpcUrl);
    const providerB = new ethers.JsonRpcProvider(CONFIG.chainB.rpcUrl);
    const walletA = new ethers.Wallet(CONFIG.chainA.privateKey, providerA);
    const walletB = new ethers.Wallet(CONFIG.chainB.privateKey, providerB);


    const publisherAddress = CONFIG.chainA.contracts.publisher;
    const executorAddress = CONFIG.chainA.contracts.executor;
    const verifierAddress = CONFIG.chainB.contracts.verifier;

    console.log("Relayer is configured with the following addresses:");
    console.log(`  > Listening for proposals on Publisher (Chain A): ${publisherAddress}`);
    console.log(`  > Will authorize proposals on Executor (Chain A): ${executorAddress}`);
    console.log(`  > Will initialize proposals on Verifier (Chain B): ${verifierAddress}`);
    console.log("\nNOTE: If these addresses do not match the ones deployed by your script, the relayer will not work.");
    
    const publisher = new ethers.Contract(publisherAddress, require("../out/IGovernanceRootPublisher.sol/IGovernanceRootPublisher.json").abi, walletA);
    const executor = new ethers.Contract(executorAddress, require("../out/IGovernanceExecutor.sol/IGovernanceExecutor.json").abi, walletA);
    const verifier = new ethers.Contract(verifierAddress, require("../out/VoteVerifier.sol/VoteVerifier.json").abi, walletB);

    console.log("\nListening for events on both chains...");
    publisher.on("ProposalCreated", (proposalId, root, actionHash, snapshotBlock, exchangeRate, endTime) => {
        console.log(`[Chain A] Detected ProposalCreated #${proposalId} with endTime ${endTime}`);
        verifier.initializeProposal(proposalId, root, actionHash, ethers.parseEther("0.1"), ethers.parseEther("0.51"), endTime)
            .then(tx => console.log(`  > Initialized on Chain B. Tx: ${tx.hash}`))
            .catch(err => console.error("Error relaying proposal to Chain B:", err.reason || err));
    });
    verifier.on("ProposalPassed", (proposalId, actionDataHash) => {
        console.log(`[Chain B] Detected ProposalPassed #${proposalId}`);
        executor.authorizeProposal(actionDataHash)
            .then(tx => console.log(`  > Authorized on Chain A. Tx: ${tx.hash}`))
            .catch(err => console.error("Error relaying authorization to Chain A:", err.reason || err));
    });
}

// =================================================================================================
// SCRIPT: SIGN AND CAST VOTE
// =================================================================================================
async function signAndCastVote(support) {
    const providerA = new ethers.JsonRpcProvider(CONFIG.chainA.rpcUrl);
    const walletA = new ethers.Wallet(CONFIG.chainA.privateKey, providerA);

    const publisher = new ethers.Contract(CONFIG.chainA.contracts.publisher, require("../out/GovernanceRootPublisher.sol/GovernanceRootPublisher.json").abi, walletA);
    const proposalId = await publisher.getLatestProposalId();
    if (proposalId === 0n) throw new Error("No proposals found on Chain A. Cannot cast vote.");

    console.log(`--- Signing and Casting Vote for Proposal ${proposalId} ---`);
    const providerB = new ethers.JsonRpcProvider(CONFIG.chainB.rpcUrl);
    const voterPrivateKey = "0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d"; // Anvil #1
    const voterWallet = new ethers.Wallet(voterPrivateKey, providerB);
    const voterAddress = voterWallet.address;
    const verifier = new ethers.Contract(CONFIG.chainB.contracts.verifier, require("../out/VoteVerifier.sol/VoteVerifier.json").abi, voterWallet);
    

    console.log("Checking if proposal is initialized on Chain B...");
    let isInitialized = false;
    for (let i = 0; i < 5; i++) { // Retry up to 5 times (10 seconds total)
        const proposalInfo = await verifier.proposalInfo(proposalId);
        if (proposalInfo.powerMerkleRoot !== ethers.ZeroHash) {
            isInitialized = true;
            console.log("  > Proposal is initialized.");
            break;
        }
        console.log("  > Proposal not yet initialized, waiting 2 seconds...");
        await new Promise(resolve => setTimeout(resolve, 2000));
    }

    if (!isInitialized) {
        throw new Error(`Proposal ${proposalId} was not initialized on Chain B in time.`);
    }
    
    const proofFile = `proposals/proposal_${proposalId}_proofs.json`;
    if (!fs.existsSync(proofFile)) throw new Error(`Proof file not found: ${proofFile}. Run 'generate-merkle'.`);
    const proofs = JSON.parse(fs.readFileSync(proofFile));
    const voterInfo = proofs[voterAddress];
    if (!voterInfo) throw new Error(`Voter ${voterAddress} not found in proof file.`);
    
    const domain = { name: "VoteVerifier", version: "1", chainId: (await providerB.getNetwork()).chainId, verifyingContract: await verifier.getAddress() };
    const types = { Vote: [ { name: "proposalId", type: "uint256" }, { name: "voter", type: "address" }, { name: "power", type: "uint256" }, { name: "support", type: "bool" }, { name: "nonce", type: "uint256" }, { name: "deadline", type: "uint256" } ] };
    const nonce = await verifier.nonces(voterAddress);
    const deadline = Math.floor(Date.now() / 1000) + 3600;
    const value = { proposalId, voter: voterAddress, power: voterInfo.power, support, nonce, deadline };
    
    const signature = await voterWallet.signTypedData(domain, types, value);
    console.log("Signature created:", signature);
    console.log("Casting vote on-chain...");
    try {
        const tx = await verifier.castVoteBySig(value, voterInfo.proof, signature);
        await tx.wait();
        console.log(`Vote cast successfully! Tx: ${tx.hash}`);
    } catch (error) {
        console.error("Failed to cast vote:", error.reason || error);
    }
}


// =================================================================================================
// SCRIPT: CALCULATE ACTION HASH
// =================================================================================================
async function calculateActionHash(target, value, data) {
    const hash = ethers.keccak256(
        ethers.AbiCoder.defaultAbiCoder().encode(
            ["address", "uint256", "bytes"],
            [target, value, data]
        )
    );
    console.log(hash);
}

// =================================================================================================
// MAIN CLI HANDLER
// =================================================================================================
async function main() {
    const args = process.argv.slice(2);
    const command = args[0];

    if (command === "generate-merkle") await generateMerkleRootForProposal(parseInt(args[1]));
    else if (command === "generate-merkle-root") await generateAndOutputMerkleRoot(args[1]);
    else if (command === "run-relayer") await runRelayer();
    else if (command === "sign-and-cast-vote") await signAndCastVote(args[2] === 'true');
    else if (command === "calculate-hash") await calculateActionHash(args[1], args[2], args[3]);
    else {
        console.log("Usage:");
        console.log("  node scripts.js generate-merkle <proposalId>");
        console.log("  node scripts.js run-relayer");
        console.log("  node scripts.js sign-and-cast-vote <proposalId> <support>");
        console.log("  node scripts.js calculate-hash <target> <value> <data>");
    }
}

main().catch((error) => {
    console.error(error);
    process.exit(1);
});
