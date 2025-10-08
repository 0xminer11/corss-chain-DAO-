// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";


interface IStakingVault {
    struct Withdrawal {
        address owner;
        uint256 assetsOwed;
        uint256 availableAt;
    }

    function asset() external view returns (IERC20);
    function totalAssets() external view returns (uint256);
    function exchangeRate() external view returns (uint256);
}