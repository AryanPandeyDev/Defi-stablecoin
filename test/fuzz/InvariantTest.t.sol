// SPDX-License-Identifier: MIT

pragma solidity ^0.8.20;

import {Test, console} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {DeployDSC} from "../../script/DeployDSC.s.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {MockV3Aggregator} from "@chainlink/contracts/src/v0.8/tests/MockV3Aggregator.sol";
import {ERC20Mock} from "../mocks/ERC20Mock.sol";
import {Handler} from "./Handler.t.sol";

contract InvariantTest is StdInvariant, Test {
    DSCEngine public dscEngine;
    DecentralizedStableCoin public dsc;
    HelperConfig public helperConfig;
    address public weth;
    address public wbtc;
    address public ethUsdPriceFeed;
    address public btcUsdPriceFeed;
    address public USER = makeAddr("user");
    Handler public handler;
    address public USER2 = makeAddr("liquidator");

    function setUp() public {
        DeployDSC deployer = new DeployDSC();
        (dsc, dscEngine, helperConfig) = deployer.run();
        (ethUsdPriceFeed, btcUsdPriceFeed, weth, wbtc,) = helperConfig.activeNetworkConfig();
        handler = new Handler(dscEngine, dsc);
        ERC20Mock(weth).mint(USER, 1000 ether);
        ERC20Mock(weth).mint(USER2, 1000 ether);
        targetContract(address(handler));
    }

    function invariant_protocolMustHaveMoreValueThanTotalSupply() public view {
        uint256 totalSupply = dsc.totalSupply();
        uint256 totalwethDeposited = ERC20Mock(weth).balanceOf(address(dscEngine));
        uint256 totalwbtcDeposited = ERC20Mock(wbtc).balanceOf(address(dscEngine));

        uint256 totalUsdValueOfweth = dscEngine.getUsdValue(weth, totalwethDeposited);
        uint256 totalUsdValueOfwbtc = dscEngine.getUsdValue(wbtc, totalwbtcDeposited);

        console.log("wethValue: %s", totalUsdValueOfweth);
        console.log("wbtcValue: %s", totalUsdValueOfwbtc);
        console.log("totalSupply: %s", totalSupply);
        console.log("times it is called: %s", handler.timesItIsCalled());

        assert(totalUsdValueOfweth + totalUsdValueOfwbtc >= totalSupply);
    }

    function invariant_gettersShouldNotRevert() public view {
        dscEngine.getCollateralTokens();
        dscEngine.getCollateralBalanceOfUser(weth, USER);
        dscEngine.getCollateralBalanceOfUser(wbtc, USER);
        dscEngine.getDscMinted(USER);
        dscEngine.getAccountCollateralValue(USER);
        dscEngine.getAccountInformation(USER);
        dscEngine.getLiquidationBonus();
        dscEngine.getTokenAmountFromUsd(weth, 1000e18);
        dscEngine.getTokenAmountFromUsd(wbtc, 1000e18);
        dscEngine.getUsdValue(weth, 1 ether);
        dscEngine.getUsdValue(wbtc, 1 ether);
    }
}
