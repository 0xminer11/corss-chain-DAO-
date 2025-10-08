// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "../src/GovernanceExecutor.sol";
import "@openzeppelin/contracts/utils/Address.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

// Mock contract to test GovernanceExecutor execution calls
contract MockTarget is Ownable {
    constructor() Ownable(msg.sender) {}
    event Executed(address caller, uint256 value, string message);

    function executeWithValue(string memory message) external payable {
        emit Executed(msg.sender, msg.value, message);
    }
}

/**
 * @title GovernanceExecutorTest
 * @dev A dedicated test suite for the GovernanceExecutor contract.
 */
contract GovernanceExecutorTest is Test {
    // Contracts
    GovernanceExecutor public executor;
    MockTarget public target;

    // Users
    address public owner = address(0x1);
    address public nonOwner = address(0x2);

    function setUp() public {
        vm.startPrank(owner);
        executor = new GovernanceExecutor(owner);
        target = new MockTarget();
        vm.stopPrank();
    }

    /*
    ////////////////////////////////////////////////////////////////////////////
    //                      GOVERNANCE EXECUTOR TESTS                         //
    ////////////////////////////////////////////////////////////////////////////
    */

    function test_AuthorizeAndExecute() public {
        string memory message = "Proposal Executed!";
        bytes memory callData = abi.encodeWithSignature("executeWithValue(string)", message);
        uint256 value = 1 ether;
        bytes32 actionDataHash = keccak256(abi.encode(address(target), value, callData));
        
        // 1. Authorize (only owner can do this)
        vm.prank(owner);
        executor.authorizeProposal(actionDataHash);
        assertTrue(executor.isAuthorized(actionDataHash), "Proposal should be authorized");

        // 2. Fund the executor contract so it can make the call with value
        vm.deal(address(executor), value); 
        
        // 3. Expect the event from the target contract
        vm.expectEmit(true, true, false, true);
        emit MockTarget.Executed(address(executor), value, message);

        // 4. Execute (anyone can do this now)
        vm.prank(nonOwner); 
        executor.execute(address(target), value, callData);

        // 5. Check that authorization is revoked
        assertFalse(executor.isAuthorized(actionDataHash), "Authorization should be revoked after execution");
    }
    
    function test_Fail_AuthorizeNotOwner() public {
        bytes32 actionDataHash = keccak256("test");
        vm.prank(nonOwner);
        vm.expectRevert("Not authorized relayer");
        executor.authorizeProposal(actionDataHash);
    }

    function test_Fail_ExecuteUnauthorized() public {
        bytes memory callData = abi.encodeWithSignature("executeWithValue(string)", "test");
        vm.prank(nonOwner); 
        vm.expectRevert("Proposal not authorized");
        executor.execute(address(target), 0, callData);
    }

    function test_Fail_ExecuteTwice() public {
        bytes memory callData = abi.encodeWithSignature("executeWithValue(string)", "test");
        bytes32 actionDataHash = keccak256(abi.encode(address(target), 0, callData));
        
        // Authorize
        vm.prank(owner);
        executor.authorizeProposal(actionDataHash);
        
        // First execution (succeeds)
        vm.prank(nonOwner);
        executor.execute(address(target), 0, callData);
        
        // Second execution (fails)
        vm.prank(nonOwner);
        vm.expectRevert("Proposal not authorized");
        executor.execute(address(target), 0, callData);
    }
}
