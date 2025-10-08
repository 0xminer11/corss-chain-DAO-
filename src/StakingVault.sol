// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/math/Math.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from"@openzeppelin/contracts/access/Ownable.sol";
import {IStakingVault} from "./interfaces/IStakingVault.sol";
import {IStakingToken} from "./interfaces/IStakingToken.sol";
import {IWithdrawalNFT} from "./interfaces/IWithdrawalNFT.sol";
/**
 * @title StakingVault
 * @dev Manages asset deposits, LST minting, and time-locked withdrawals.
 * This contract follows a shares model similar to ERC-4626.
 */
contract StakingVault is IStakingVault, ReentrancyGuard, Ownable {
    using SafeERC20 for IERC20;

    event Deposit(address indexed caller, address indexed receiver, uint256 assets, uint256 shares);
    event WithdrawInitiated(address indexed caller, address indexed owner, uint256 assets, uint256 shares, uint256 tokenId);
    event Claimed(address indexed owner, uint256 assets, uint256 tokenId);
    event RewardsDistributed(address indexed caller, uint256 amount);

    IERC20 public immutable asset;
    IStakingToken public immutable LST;
    IWithdrawalNFT public immutable withdrawalNFT;

    uint256 public constant UNBONDING_PERIOD = 7 days;

    mapping(uint256 => Withdrawal) public withdrawals;

    constructor(
        address assetAddress,
        address lstAddress,
        address nftAddress
    ) Ownable(msg.sender) {
        asset = IERC20(assetAddress);
        LST = IStakingToken(lstAddress);
        withdrawalNFT = IWithdrawalNFT(nftAddress);
    }

    function totalAssets() public view returns (uint256) {
        return asset.balanceOf(address(this));
    }

    function exchangeRate() public view returns (uint256) {
        uint256 supply = LST.totalSupply();
        if (supply == 0) {
            return 1e18; // Default rate is 1:1
        }
        // exchangeRate = totalAssets * 1e18 / totalShares
        return Math.mulDiv(totalAssets(), 1e18, supply);
    }

    function deposit(uint256 assets, address receiver) external nonReentrant returns (uint256 shares) {
        require(assets > 0, "Deposit must be > 0");
        uint256 _totalAssetsBefore = totalAssets();
        asset.safeTransferFrom(msg.sender, address(this), assets);

        uint256 supply = LST.totalSupply();
        if (supply == 0) {
            shares = assets;
        } else {
            // shares = assets * totalShares / totalAssets (before deposit)
            shares = Math.mulDiv(assets, supply, _totalAssetsBefore);
        }

        LST.mint(receiver, shares);
        emit Deposit(msg.sender, receiver, assets, shares);
    }

    function initiateWithdraw(uint256 shares, address owner) external nonReentrant returns (uint256 assets) {
        require(shares > 0, "Must withdraw > 0 shares");
        uint256 supply = LST.totalSupply();
        uint256 _totalAssets = totalAssets();
        
        // assets = shares * totalAssets / totalShares
        assets = Math.mulDiv(shares, _totalAssets, supply);
        
        LST.burn(msg.sender, shares);
        
        uint256 tokenId = withdrawalNFT.safeMint(owner);
        withdrawals[tokenId] = Withdrawal({
            owner: owner,
            assetsOwed: assets,
            availableAt: block.timestamp + UNBONDING_PERIOD
        });

        emit WithdrawInitiated(msg.sender, owner, assets, shares, tokenId);
    }

    function claim(uint256 tokenId) external nonReentrant {
        Withdrawal storage w = withdrawals[tokenId];
        require(w.owner == msg.sender, "Not owner of NFT");
        require(block.timestamp >= w.availableAt, "Unbonding period not over");
        require(withdrawalNFT.ownerOf(tokenId) == msg.sender, "Caller must own NFT");

        uint256 assetsToClaim = w.assetsOwed;
        delete withdrawals[tokenId];
        withdrawalNFT.burn(tokenId);

        asset.safeTransfer(msg.sender, assetsToClaim);
        emit Claimed(msg.sender, assetsToClaim, tokenId);
    }

    function distributeRewards(uint256 amount) external onlyOwner {
        asset.safeTransferFrom(msg.sender, address(this), amount);
        emit RewardsDistributed(msg.sender, amount);
    }
}