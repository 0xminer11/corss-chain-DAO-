// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/StakingToken.sol";
import "../src/WithdrawalNFT.sol";
import "../src/StakingVault.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";


// A minimal mock ERC20 for setup
contract MockERC20ForSetup is ERC20 {
    constructor() ERC20("Mock", "M") {}
    function mint(address to, uint256 amount) external { _mint(to, amount); }
}

/**
 * @title StakingTokenTest
 * @dev A dedicated test suite for the StakingToken contract.
 * It verifies ownership, minting, and burning permissions.
 */
contract StakingTokenTest is Test {
    // Contracts
    StakingVault public vault;
    StakingToken public lst;
    WithdrawalNFT public nft;
    MockERC20ForSetup public asset;

    // Users
    address public owner = address(0x1);
    address public alice = address(0x2);

    function setUp() public {
        vm.startPrank(owner);
        
        // 1. Deploy contracts needed for context
        asset = new MockERC20ForSetup();
        lst = new StakingToken("Staking Token", "ST");
        nft = new WithdrawalNFT("Withdrawal NFT", "WNFT");
        
        vault = new StakingVault(address(asset), address(lst), address(nft));

        // 2. Grant vault minting/burning rights for both tokens
        lst.transferOwnership(address(vault));
        nft.transferOwnership(address(vault));

        vm.stopPrank();

        // 3. Fund user with mock assets to allow depositing
        asset.mint(alice, 1000 * 1e18);

        // 4. User approves vault to spend their assets
        vm.startPrank(alice);
        asset.approve(address(vault), type(uint256).max);
        vm.stopPrank();
    }

    function test_StakingToken_InitialState() public {
        assertEq(lst.name(), "Staking Token", "Token name is incorrect");
        assertEq(lst.symbol(), "ST", "Token symbol is incorrect");
        assertEq(lst.totalSupply(), 0, "Initial total supply should be 0");
        // After setup, the vault should be the owner
        assertEq(lst.owner(), address(vault), "Vault should be the owner of the LST contract");
    }

    function test_Fail_StakingToken_MintNotOwner() public {
        // The original deployer (owner) should not be able to mint after ownership transfer
        vm.startPrank(owner);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, owner));
        lst.mint(alice, 100 * 1e18);
        vm.stopPrank();

        // A random user should not be able to mint
        vm.startPrank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        lst.mint(alice, 100 * 1e18);
        vm.stopPrank();
    }

    function test_Fail_StakingToken_BurnNotOwner() public {
        // 1. Mint some tokens via the vault to have something to burn
        vm.prank(alice);
        vault.deposit(100 * 1e18, alice);
        
        uint256 aliceBalance = lst.balanceOf(alice);
        assertTrue(aliceBalance > 0, "Alice should have a balance to burn");

        // 2. The original deployer (owner) tries to burn, which should fail
        vm.startPrank(owner);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, owner));
        lst.burn(alice, aliceBalance);
        vm.stopPrank();

        // 3. Alice tries to burn her own tokens directly, which should also fail
        vm.startPrank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        lst.burn(alice, aliceBalance);
        vm.stopPrank();
    }

    function test_StakingToken_OnlyVaultCanMintAndBurn() public {
        // Minting happens via vault.deposit
        vm.prank(alice);
        uint256 shares = vault.deposit(100 * 1e18, alice);
        assertEq(lst.balanceOf(alice), shares, "Minting via vault failed");

        // Burning happens via vault.initiateWithdraw
        vm.prank(alice);
        vault.initiateWithdraw(shares, alice);
        assertEq(lst.balanceOf(alice), 0, "Burning via vault failed");
    }
}