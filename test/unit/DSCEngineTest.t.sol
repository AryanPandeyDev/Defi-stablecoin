// SPDX-License-Identifier: MIT

pragma solidity ^0.8.20;

import {console, Test} from "forge-std/Test.sol";
import {DeployDSC} from "../../script/DeployDSC.s.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {AggregatorV3Interface} from "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";
import {MockV3Aggregator} from "@chainlink/contracts/src/v0.8/tests/MockV3Aggregator.sol";
import {ERC20Mock} from "../mocks/ERC20Mock.sol";
import {OracleLib} from "../../src/libraries/OracleLib.sol";

contract DSCEngineTest is Test {
    DSCEngine public dscEngine;
    DecentralizedStableCoin public dsc;
    HelperConfig public helperConfig;
    address public weth;
    address public ethUsdPriceFeed;
    address public btcUsdPriceFeed;
    address public USER = makeAddr("user");
    address public USER2 = makeAddr("liquidator");

    function setUp() public {
        DeployDSC deployer = new DeployDSC();
        (dsc, dscEngine, helperConfig) = deployer.run();
        (ethUsdPriceFeed, btcUsdPriceFeed, weth,,) = helperConfig.activeNetworkConfig();
        ERC20Mock(weth).mint(USER, 1000 ether);
        ERC20Mock(weth).mint(USER2, 1000 ether);
    }

    modifier depositedCollateral() {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dscEngine), 1000 ether);
        dscEngine.depositCollateral(weth, 1000 ether);
        vm.stopPrank();
        _;
    }

    modifier depositedCollateralSmall() {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dscEngine), 10 ether);
        dscEngine.depositCollateral(weth, 10 ether);
        vm.stopPrank();
        _;
    }

    function testGetUSDValue() public view {
        uint256 ethAmount = 15e18;
        uint256 expectedUsdValue = 30_000e18;
        uint256 actualUsdValue = dscEngine.getUsdValue(weth, ethAmount);
        assertEq(expectedUsdValue, actualUsdValue);
    }

    function testRevertsIfCollateralZero() public {
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        dscEngine.depositCollateral(weth, 0);
    }

    function testRevertsIfTokenLengthDoesntMatchThePriceFeedLength() public {
        address[] memory tokens = new address[](1);
        address[] memory priceFeeds = new address[](2);
        tokens[0] = weth;
        priceFeeds[0] = ethUsdPriceFeed;
        priceFeeds[1] = btcUsdPriceFeed;
        vm.expectRevert(DSCEngine.DSCEngine__TokenAddressesAndPriceFeedAddressesAmountsDontMatch.selector);
        new DSCEngine(tokens, priceFeeds, address(dsc));
    }

    function testgetTokenAmountFromUsd() public view {
        uint256 usdAmount = 100 ether;
        uint256 expectedWeth = 0.05 ether;
        uint256 actualEthAmount = dscEngine.getTokenAmountFromUsd(weth, usdAmount);
        assertEq(expectedWeth, actualEthAmount);
    }

    function testRevertsWithUnapprovedCollateral() public {
        ERC20Mock unapprovedToken = new ERC20Mock("abc", "abc", msg.sender, 0);
        vm.expectRevert(abi.encodeWithSelector(DSCEngine.DSCEngine__TokenNotAllowed.selector, address(unapprovedToken)));
        dscEngine.depositCollateral(address(unapprovedToken), 1e18);
    }

    function testCanDepositCollateralAndGetAccountInfo() public depositedCollateral {
        (uint256 totalDscMinted, uint256 collateralValueInUsd) = dscEngine.getAccountInformation(USER);

        uint256 expectedCollateralValueInUsd = dscEngine.getUsdValue(weth, 1000e18);
        assertEq(totalDscMinted, 0);
        assertEq(collateralValueInUsd, expectedCollateralValueInUsd);
    }

    function testLiquidateRevertsIfHealthFactorIsAboveMinimum() public depositedCollateral {
        vm.expectRevert(DSCEngine.DSCEngine__HealthFactorOk.selector);
        dscEngine.liquidate(USER, weth, 100 ether);
    }

    function testLiquidateRevertsIfDebtToCoverIsZero() public depositedCollateral {
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        dscEngine.liquidate(USER, weth, 0);
    }

    function testLiquidateReducesTheLiquidatorsDebtAndCollateral() external depositedCollateral {
        vm.prank(address(dscEngine));
        dsc.mint(USER2, 1000000 ether); //mint dsc to USER 2
        uint256 balanceOfUser2Before = dsc.balanceOf(USER2); // balance of dsc before they liquidate
        uint256 wethOfUser2Before = ERC20Mock(weth).balanceOf(USER2); //balance of thier collateral before they liquidate
        uint256 debtToCover = 400000 ether;
        // mint some dsc to the user so they are underwater
        vm.prank(USER);
        //user mints 600000 dsc
        dscEngine.mintDSC(600000 ether);

        MockV3Aggregator priceFeed = MockV3Aggregator(ethUsdPriceFeed);
        priceFeed.updateAnswer(1000e8); // drop the price of eth to 1000
        uint256 collateralOfUserBeforeLiquidation = dscEngine.getAccountCollateralValue(USER);
        uint256 tokenAmountThatUser2GetsWithoutBonus = dscEngine.getTokenAmountFromUsd(weth, debtToCover);
        uint256 liquidationBonus = dscEngine.getLiquidationBonus();
        uint256 tokenAmountThatUser2GetsWithBonus =
            tokenAmountThatUser2GetsWithoutBonus + ((tokenAmountThatUser2GetsWithoutBonus * liquidationBonus) / 100);
        uint256 collateralOfUserToBeReedemed = dscEngine.getUsdValue(weth, tokenAmountThatUser2GetsWithBonus);
        uint256 dscMintedByUserBeforeLiquidation = dscEngine.getDscMinted(USER);

        vm.startPrank(USER2);
        dsc.approve(address(dscEngine), debtToCover);
        dscEngine.liquidate(USER, weth, debtToCover);
        vm.stopPrank();

        uint256 collateralOfUserAfterLiquidation = dscEngine.getAccountCollateralValue(USER);
        uint256 balanceOfUser2After = dsc.balanceOf(USER2);
        uint256 wethOfUser2After = ERC20Mock(weth).balanceOf(USER2);
        uint256 dscMintedByUserAfterLiquidation = dscEngine.getDscMinted(USER);

        assert(collateralOfUserAfterLiquidation == collateralOfUserBeforeLiquidation - collateralOfUserToBeReedemed);
        assert(balanceOfUser2After == balanceOfUser2Before - debtToCover);
        assert(wethOfUser2After == wethOfUser2Before + tokenAmountThatUser2GetsWithBonus);
        assert(dscMintedByUserAfterLiquidation == dscMintedByUserBeforeLiquidation - debtToCover);
    }

    function testBurnDscReducedDscMinted() external depositedCollateral {
        vm.startPrank(USER);
        dscEngine.mintDSC(10000 ether);
        uint256 dscMintedBeforeBurned = dscEngine.getDscMinted(USER);
        dsc.approve(address(dscEngine), 10000 ether);
        dscEngine.burnDsc(10000 ether);
        vm.stopPrank();
        uint256 dscMintedAfterBurned = dscEngine.getDscMinted(USER);
        assert(dscMintedAfterBurned == dscMintedBeforeBurned - 10000 ether);
    }

    function testDepositCollateralAndMintDscMintsAndTracksDebt() public {
        uint256 collateralAmount = 10 ether;
        uint256 dscToMint = 1000 ether;

        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dscEngine), collateralAmount);
        dscEngine.depositCollateralAndMintDSC(weth, collateralAmount, dscToMint);
        vm.stopPrank();

        assertEq(dscEngine.getDscMinted(USER), dscToMint);
        assertEq(dsc.balanceOf(USER), dscToMint);
        assertEq(dscEngine.getCollateralBalanceOfUser(weth, USER), collateralAmount);
    }

    function testMintRevertsIfHealthFactorWouldBreak() public depositedCollateralSmall {
        // 10 WETH * $2000 = $20,000 collateral => max mint at threshold 50% is 10,000 DSC
        vm.startPrank(USER);
        vm.expectPartialRevert(DSCEngine.DSCEngine__BreaksHealthFactor.selector);
        dscEngine.mintDSC(10_001 ether);
        vm.stopPrank();
    }

    function testRedeemCollateralRevertsIfHealthFactorWouldBreak() public depositedCollateralSmall {
        // Mint right up to the threshold, then attempt to redeem any collateral
        vm.startPrank(USER);
        dscEngine.mintDSC(10_000 ether);
        vm.expectPartialRevert(DSCEngine.DSCEngine__BreaksHealthFactor.selector);
        dscEngine.redeemCollateral(weth, 1);
        vm.stopPrank();
    }

    function testRedeemCollateralForDscBurnsThenRedeems() public depositedCollateralSmall {
        vm.startPrank(USER);
        dscEngine.mintDSC(1_000 ether);
        dsc.approve(address(dscEngine), 500 ether);

        uint256 userWethBefore = ERC20Mock(weth).balanceOf(USER);
        dscEngine.redeemCollateralForDsc(weth, 1 ether, 500 ether);
        vm.stopPrank();

        assertEq(dscEngine.getDscMinted(USER), 500 ether);
        assertEq(ERC20Mock(weth).balanceOf(USER), userWethBefore + 1 ether);
    }

    function testGetUsdValueRevertsIfPriceIsStale() public {
        MockV3Aggregator priceFeed = MockV3Aggregator(ethUsdPriceFeed);
        // Move time forward so the last price is stale per OracleLib timeout.
        vm.warp(block.timestamp + OracleLib.getTimeout(AggregatorV3Interface(address(priceFeed))) + 1);

        vm.expectRevert(OracleLib.OracleLib__StalePrice.selector);
        dscEngine.getUsdValue(weth, 1 ether);
    }
}
