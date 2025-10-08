// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "forge-std/console.sol";
import "../src/GovernanceExecutor.sol";
import "../src/GovernanceRootPublisher.sol";
import "../src/StakingVault.sol";
import "../src/VoteVerifier.sol";
import "../src/StakingToken.sol";
import "../src/WithdrawalNFT.sol";
import '../test/GovernanceRootPublisher.t.sol';

/**
 * @title DeployScript
 * @dev Deploys the entire suite of contracts for the Staking and Governance protocol.
 * This script is designed to be run with Foundry's `forge script`.
 */
contract DeployScript is Script {
    function run() external {
        // Load the private key from an environment variable for security.
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        if (deployerPrivateKey == 0) {
            revert("PRIVATE_KEY environment variable not set.");
        }
        address deployer = vm.addr(deployerPrivateKey);

        console.log("---");
        console.log("Deploying contracts with the account:", deployer);
        console.log("---");

        vm.startBroadcast(deployerPrivateKey);

        /*
        ////////////////////////////////////////////////////////////////////////////
        //                         DEPLOY CHAIN A CONTRACTS                         //
        ////////////////////////////////////////////////////////////////////////////
        */
        MockERC20 asset = new MockERC20();
        console.log("  -> Asset deployed to:", address(asset));

        StakingToken lst = new StakingToken("Staking Token", "ST");
        console.log("  -> StakingToken deployed to:", address(lst));

        WithdrawalNFT nft = new WithdrawalNFT("Withdrawal NFT", "WNFT");
        console.log("  -> WithdrawalNFT deployed to:", address(nft));

        StakingVault vault = new StakingVault(address(asset), address(lst), address(nft));
        console.log("  -> StakingVault deployed to:", address(vault));

        GovernanceRootPublisher publisher = new GovernanceRootPublisher(address(vault));
        console.log("  -> GovernanceRootPublisher deployed to:", address(publisher));

        GovernanceExecutor executor = new GovernanceExecutor(deployer);
        console.log("  -> GovernanceExecutor deployed to:", address(executor));

        lst.transferOwnership(address(vault));
        console.log("  -> StakingToken Contract Ownership transferred to ", address(vault));

        nft.transferOwnership(address(vault));
        console.log("  -> WithdrawalNFT Contract Ownership transferred to ", address(vault));


        // The deployer is assumed to be the trusted relayer for initialization.
        VoteVerifier verifier = new VoteVerifier("Verfier","VFR");
        console.log("  -> VoteVerifier deployed to:", address(verifier));
        console.log("\n deployment complete.");
        console.log("---");
        vm.stopBroadcast();
    }
}
