// SPDX-License-Identifier: MIT

pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {ERC20Mock} from "../mocks/ERC20Mock.sol";
import {MockV3Aggregator} from "@chainlink/contracts/src/v0.8/tests/MockV3Aggregator.sol";

contract Handler is Test {
    DSCEngine dscEngine;
    DecentralizedStableCoin dsc;

    ERC20Mock weth;
    ERC20Mock wbtc;

    uint256 public timesItIsCalled;
    address[] public usersWithCollateralDeposited;
    MockV3Aggregator ethUsdPriceFeed;
    MockV3Aggregator btcUsdPriceFeed;

    uint256 constant MAX_DEPOSIT = type(uint96).max;

    constructor(DSCEngine _dscEngine, DecentralizedStableCoin _dsc) {
        dscEngine = _dscEngine;
        dsc = _dsc;

        address[] memory collateralTokens = dscEngine.getCollateralTokens();
        weth = ERC20Mock(collateralTokens[0]);
        wbtc = ERC20Mock(collateralTokens[1]);
        dscEngine.getTokenCollateralPriceFeed(address(weth));
        dscEngine.getTokenCollateralPriceFeed(address(wbtc));
    }

    function depositCollateral(uint256 collateralSeed, uint256 collateralAmount) external {
        ERC20Mock collateral = _getCollateralSeed(collateralSeed);
        uint256 amountCollateral = bound(collateralAmount, 1, MAX_DEPOSIT);

        vm.startPrank(msg.sender);
        collateral.mint(msg.sender, amountCollateral);
        collateral.approve(address(dscEngine), amountCollateral);
        dscEngine.depositCollateral(address(collateral), amountCollateral);
        vm.stopPrank();

        usersWithCollateralDeposited.push(msg.sender);
    }

    function _getCollateralSeed(uint256 seed) private view returns (ERC20Mock) {
        if (seed % 2 == 0) {
            return weth;
        } else {
            return wbtc;
        }
    }

    function mintDsc(uint256 mintAmount, uint256 addressSeed) external {
        if (usersWithCollateralDeposited.length == 0) {
            return;
        }
        address sender = usersWithCollateralDeposited[addressSeed % usersWithCollateralDeposited.length];

        (uint256 totalDscMinted, uint256 totalCollateralValue) = dscEngine.getAccountInformation(sender);

        int256 maxDscToMint = (int256(totalCollateralValue) / 2) - int256(totalDscMinted);
        if (maxDscToMint <= 0) {
            return;
        }
        mintAmount = bound(mintAmount, 0, uint256(maxDscToMint));
        if (mintAmount == 0) {
            return;
        }
        vm.startPrank(sender);
        dscEngine.mintDSC(mintAmount);
        vm.stopPrank();
        timesItIsCalled++;
    }

    function redeemCollateral(uint256 collateralSeed, uint256 collateralAmount) external {
        if (usersWithCollateralDeposited.length == 0) {
            return;
        }
        address sender = usersWithCollateralDeposited[collateralSeed % usersWithCollateralDeposited.length];
        ERC20Mock collateral = _getCollateralSeed(collateralSeed);
        uint256 maxCollateralToRedeem = dscEngine.getCollateralBalanceOfUser(address(collateral), sender);
        uint256 amountCollateral = bound(collateralAmount, 0, maxCollateralToRedeem);

        if (amountCollateral == 0) {
            return;
        }

        vm.startPrank(sender);
        dscEngine.redeemCollateral(address(collateral), amountCollateral);
        vm.stopPrank();
    }
}
