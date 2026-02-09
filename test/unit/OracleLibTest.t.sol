// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {AggregatorV3Interface} from "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";
import {MockV3Aggregator} from "@chainlink/contracts/src/v0.8/tests/MockV3Aggregator.sol";
import {OracleLib} from "../../src/libraries/OracleLib.sol";

contract OracleLibTest is Test {
    using OracleLib for AggregatorV3Interface;

    MockV3Aggregator private mockFeed;

    function setUp() public {
        mockFeed = new MockV3Aggregator(8, 2_000e8);
    }

    function testGetTimeoutIsThreeHours() public pure {
        assertEq(OracleLib.getTimeout(AggregatorV3Interface(address(1))), 3 hours);
    }

    function testStaleCheckLatestRoundDataReturnsValuesWhenFresh() public view {
        (uint80 roundId, int256 answer,, uint256 updatedAt, uint80 answeredInRound) =
            AggregatorV3Interface(address(mockFeed)).staleCheckLatestRoundData();

        assertEq(roundId, 1);
        assertEq(answer, 2_000e8);
        assertEq(answeredInRound, 1);
        assertEq(updatedAt, block.timestamp);
    }

    function testStaleCheckLatestRoundDataRevertsIfUpdatedAtIsZero() public {
        mockFeed.updateRoundData(2, 2_000e8, 0, 0);
        vm.expectRevert(OracleLib.OracleLib__StalePrice.selector);
        AggregatorV3Interface(address(mockFeed)).staleCheckLatestRoundData();
    }

    function testStaleCheckLatestRoundDataRevertsIfPriceIsStale() public {
        uint256 timeout = OracleLib.getTimeout(AggregatorV3Interface(address(mockFeed)));
        vm.warp(block.timestamp + timeout + 1);

        vm.expectRevert(OracleLib.OracleLib__StalePrice.selector);
        AggregatorV3Interface(address(mockFeed)).staleCheckLatestRoundData();
    }
}

