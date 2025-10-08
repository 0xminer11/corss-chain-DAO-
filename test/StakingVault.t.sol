// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "forge-std/console.sol";

import {StakingToken} from "../src/StakingToken.sol";
import {StakingVault} from "../src/StakingVault.sol";
import {WithdrawalNFT} from "../src/WithdrawalNFT.sol";
import "../src/GovernanceRootPublisher.sol";
import {GovernanceExecutor} from "../src/GovernanceExecutor.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IGovernanceRootPublisher} from "../src/interfaces/IGovernanceRootPublisher.sol";

// Mock ERC20 token for testing purposes
contract MockERC20 is ERC20 {
    constructor() ERC20("Mock Asset", "MAT") {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

// Mock contract to test GovernanceExecutor execution calls
contract MockTarget is Ownable {
    constructor() Ownable(msg.sender) {}
    event Executed(address caller, uint256 value, string message);

    function executeWithValue(string memory message) external payable {
        emit Executed(msg.sender, msg.value, message);
    }
}


contract testStakingVault is Test {
    // Contracts
    StakingVault public vault;
    GovernanceRootPublisher public publisher;
    GovernanceExecutor public executor;
    StakingToken public lst;
    WithdrawalNFT public nft;
    MockERC20 public asset;
    MockTarget public target;

    // Users
    address public owner = address(0x1);
    address public user1 = address(0x2);
    address public user2 = address(0x3);
    //address public relayer = address(0x4);
    function setUp() public {
        vm.startPrank(owner);
        
        // 1. Deploy contracts
        asset = new MockERC20();
        lst = new StakingToken("Staking Token", "ST");
        nft = new WithdrawalNFT("Withdrawal NFT", "WNFT");
        
        vault = new StakingVault(address(asset), address(lst), address(nft));
        publisher = new GovernanceRootPublisher(address(vault));
        executor = new GovernanceExecutor(owner);
        target = new MockTarget();

        // 2. Grant vault minting/burning rights
        lst.transferOwnership(address(vault));
        nft.transferOwnership(address(vault));

        vm.stopPrank();

        // 3. Fund users with mock assets
        asset.mint(user1, 1000 * 1e18);
        asset.mint(user2, 1000 * 1e18);

        // 4. Users approve vault to spend their assets
        vm.startPrank(user1);
        asset.approve(address(vault), type(uint256).max);
        vm.stopPrank();

        vm.startPrank(user2);
        asset.approve(address(vault), type(uint256).max);
        vm.stopPrank();
    }

    /*
    ////////////////////////////////////////////////////////////////////////////
    //                         STAKING VAULT TESTS                            //
    ////////////////////////////////////////////////////////////////////////////
    */

    function test_InitialState() public {
        assertEq(vault.totalAssets(), 0, "Initial assets should be 0");
        assertEq(lst.totalSupply(), 0, "Initial LST supply should be 0");
        assertEq(vault.exchangeRate(), 1e18, "Initial exchange rate should be 1e18");
    }

    function test_FirstDeposit() public {
        uint256 depositAmount = 100 * 1e18;
        
        vm.prank(user1);
        uint256 shares = vault.deposit(depositAmount, user1);

        assertEq(shares, depositAmount, "Shares should be 1:1 for first deposit");
        assertEq(vault.totalAssets(), depositAmount, "Vault assets should match deposit");
        assertEq(lst.balanceOf(user1), shares, "user1 LST balance should match shares");
        assertEq(asset.balanceOf(address(vault)), depositAmount, "Vault asset balance is incorrect");
    }

    function test_AppreciatingLST_WithRewards() public {
        uint256 user1Deposit = 100 * 1e18;
        uint256 rewards = 10 * 1e18;
        uint256 user2Deposit = 100 * 1e18;

        // 1. user1 deposits
        vm.prank(user1);
        vault.deposit(user1Deposit, user1);
        assertEq(vault.exchangeRate(), 1e18);

        // 2. Owner distributes rewards
        vm.startPrank(owner);
        asset.mint(owner, rewards);
        asset.approve(address(vault), rewards);
        vault.distributeRewards(rewards);
        vm.stopPrank();

        // 3. Check that exchange rate has increased
        uint256 expectedRate = ((user1Deposit + rewards) * 1e18) / user1Deposit;
        assertEq(vault.exchangeRate(), expectedRate, "Exchange rate did not increase after rewards");
        assertTrue(vault.exchangeRate() > 1e18);

        // 4. user2 deposits and gets fewer shares for the same asset amount
        vm.prank(user2);
        uint256 user2Shares = vault.deposit(user2Deposit, user2);
        assertTrue(user2Shares < user2Deposit, "user2 should receive fewer shares after rewards");
    }
    
    function test_WithdrawalLifecycle() public {
        uint256 depositAmount = 50 * 1e18;
        
        // 1. Deposit
        vm.prank(user1);
        uint256 shares = vault.deposit(depositAmount, user1);
        
        // 2. Initiate Withdraw
        vm.prank(user1);
        (uint256 assetsOwed) = vault.initiateWithdraw(shares, user1);
        
        assertEq(assetsOwed, depositAmount, "Assets owed is incorrect");
        assertEq(lst.balanceOf(user1), 0, "user1's LSTs should be burned");
        assertEq(nft.ownerOf(0), user1, "user1 should own the new NFT");
        
        (,, uint256 availableAt) = vault.withdrawals(0);
        assertEq(availableAt, block.timestamp + vault.UNBONDING_PERIOD(), "availableAt time is wrong");

        // 3. Try to claim too early (should fail)
        vm.prank(user1);
        vm.expectRevert("Unbonding period not over");
        vault.claim(0);

        // 4. Advance time and claim
        vm.warp(block.timestamp + vault.UNBONDING_PERIOD() + 1);
        
        uint256 user1BalanceBefore = asset.balanceOf(user1);
        vm.prank(user1);
        vault.claim(0);

        assertEq(asset.balanceOf(user1), user1BalanceBefore + assetsOwed, "user1 did not receive assets");
        vm.expectRevert("ERC721NonexistentToken(0)");
        nft.ownerOf(0); // NFT should be burned
    }

    function test_Fail_DepositZero() public {
        vm.prank(user1);
        vm.expectRevert("Deposit must be > 0");
        vault.deposit(0, user1);
    }
    
    function test_Fail_ClaimNotOwner() public {
        // user1 deposits and withdraws
        vm.prank(user1);
        uint256 shares = vault.deposit(100 * 1e18, user1);
        vm.prank(user1);
        vault.initiateWithdraw(shares, user1);
        
        // Warp time
        vm.warp(block.timestamp + vault.UNBONDING_PERIOD() + 1);

        // user2 tries to claim user1's NFT
        vm.prank(user2);
        vm.expectRevert("Not owner of NFT");
        vault.claim(0);
    }

    /*
    ////////////////////////////////////////////////////////////////////////////
    //                  GOVERNANCE PUBLISHER & EXECUTOR TESTS                 //
    ////////////////////////////////////////////////////////////////////////////
    */
   function test_Propose_StateCheck() public {
        bytes32 merkleRoot = keccak256("merkle_root");
        bytes32 actionHash = keccak256("action_hash");
        uint256 duration = 14 days;

        vm.prank(owner);
        uint256 proposalId = publisher.propose(merkleRoot, actionHash, duration);
        
        assertEq(proposalId, 1, "Proposal ID should be 1");

        // FIX: Destructure the tuple returned by the public getter to correctly read values
        (
            uint256 snapshotBlock,
            , // snapshotExchangeRate is not checked here, so we can skip it
            bytes32 powerMerkleRoot,
            bytes32 actionDataHash,
            uint256 endTime
        ) = publisher.proposals(proposalId);
        
        // After the transaction, `block.number` and `block.timestamp` in the test
        // context match the values from within the transaction.
        assertEq(powerMerkleRoot, merkleRoot, "Merkle root is incorrect");
        assertEq(actionDataHash, actionHash, "Action hash is incorrect");
        assertEq(endTime, block.timestamp + duration, "End time is incorrect");
   }

    function test_Fail_ProposeZeroDuration() public {
        vm.prank(owner);
        vm.expectRevert("Duration must be positive");
        publisher.propose(bytes32(0), bytes32(0), 0);
    }

    function test_AuthorizeAndExecute() public {
        string memory message = "Proposal Executed!";
        bytes memory callData = abi.encodeWithSignature("executeWithValue(string)", message);
        uint256 value = 1 ether;
        bytes32 actionDataHash = keccak256(abi.encode(address(target), value, callData));
        
        // 1. Authorize
        vm.prank(owner);
        executor.authorizeProposal(actionDataHash);
        assertTrue(executor.isAuthorized(actionDataHash), "Proposal should be authorized");

        // 2. Execute
        vm.deal(address(executor), value); // Fund the executor contract
        
        vm.expectEmit(true, true, false, true);
        emit MockTarget.Executed(address(executor), value, message);

        vm.prank(owner);
        //executor.authorizeProposal(owner);
        executor.execute(address(target), value, callData);

        assertFalse(executor.isAuthorized(actionDataHash), "Authorization should be revoked after execution");
    }

    function test_Fail_ExecuteUnauthorized() public {
        bytes memory callData = abi.encodeWithSignature("executeWithValue(string)", "test");
        vm.prank(owner);
        vm.expectRevert("Proposal not authorized");
        executor.execute(address(target), 0, callData);
    }

    function test_Fail_ExecuteTwice() public {
        bytes memory callData = abi.encodeWithSignature("executeWithValue(string)", "test");
        bytes32 actionDataHash = keccak256(abi.encode(address(target), 0, callData));
        
        vm.startPrank(owner);
        executor.authorizeProposal(actionDataHash);
        executor.execute(address(target), 0, callData); // First execution
        
        // Second execution should fail
        vm.expectRevert("Proposal not authorized");
        executor.execute(address(target), 0, callData);
        vm.stopPrank();
    }
}

