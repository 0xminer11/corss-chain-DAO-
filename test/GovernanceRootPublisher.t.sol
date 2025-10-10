// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/GovernanceRootPublisher.sol";
import "../src/StakingVault.sol";
import "../src/StakingToken.sol";
import "../src/WithdrawalNFT.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

// A minimal mock ERC20 for setup
contract MockERC20 is ERC20 {
    constructor() ERC20("Mock", "M") {
        _mint(msg.sender, 10000 * 1e18);
    }
    function mint(address to, uint256 amount) external { _mint(to, amount); }
}

/**
 * @title GovernanceRootPublisherTest
 * @dev A dedicated test suite for the GovernanceRootPublisher contract.
 */
contract GovernanceRootPublisherTest is Test {
    // Contracts
    StakingVault public vault;
    GovernanceRootPublisher public publisher;
    StakingToken public lst;
    WithdrawalNFT public nft;
    MockERC20 public asset;

    // Users
    address public owner = address(0x1);

    function setUp() public {
        vm.startPrank(owner);
        
        // 1. Deploy contracts
        asset = new MockERC20();
        lst = new StakingToken("Staking Token", "ST");
        nft = new WithdrawalNFT("Withdrawal NFT", "WNFT");
        
        vault = new StakingVault(address(asset), address(lst), address(nft));
        publisher = new GovernanceRootPublisher(address(vault));
        
        vm.stopPrank();
    }

    function test_Propose_StateCheck() public {
        bytes32 merkleRoot = keccak256("merkle_root");
        bytes32 actionHash = keccak256("action_hash");
        uint256 duration = 14 days;

        vm.prank(owner);
        uint256 proposalId = publisher.propose(merkleRoot, actionHash, duration);
        
        assertEq(proposalId, 1, "Proposal ID should be 1");

        (
            uint256 snapshotBlock,
            uint256 snapshotExchangeRate, 
            bytes32 powerMerkleRoot,
            bytes32 actionDataHash,
            uint256 endTime
        ) = publisher.proposals(proposalId);
        
        assertEq(powerMerkleRoot, merkleRoot, "Merkle root is incorrect");
        assertEq(actionDataHash, actionHash, "Action hash is incorrect");
        assertEq(endTime, block.timestamp + duration, "End time is incorrect");
    }
    
    function test_Fail_ProposeZeroDuration() public {
        vm.prank(owner);
        vm.expectRevert("Duration must be positive");
        publisher.propose(bytes32(0), bytes32(0), 0);
    }
}
