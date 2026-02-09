// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";

contract DecentralizedStableCoinTest is Test {
    DecentralizedStableCoin private dsc;
    address private USER = makeAddr("user");

    function setUp() public {
        dsc = new DecentralizedStableCoin();
    }

    function testOwnerCanMint() public {
        bool ok = dsc.mint(USER, 1 ether);
        assertTrue(ok);
        assertEq(dsc.balanceOf(USER), 1 ether);
    }

    function testMintRevertsForZeroAddress() public {
        vm.expectRevert(DecentralizedStableCoin.DecentralizedStableCoin__NotZeroAddress.selector);
        dsc.mint(address(0), 1 ether);
    }

    function testMintRevertsForZeroAmount() public {
        vm.expectRevert(DecentralizedStableCoin.DecentralizedStableCoin__AmountMustBeMoreThanZero.selector);
        dsc.mint(USER, 0);
    }

    function testNonOwnerCannotMint() public {
        vm.prank(USER);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, USER));
        dsc.mint(USER, 1 ether);
    }

    function testOwnerCanBurnOwnBalance() public {
        dsc.mint(address(this), 2 ether);
        dsc.burn(1 ether);
        assertEq(dsc.balanceOf(address(this)), 1 ether);
    }

    function testBurnRevertsForZeroAmount() public {
        vm.expectRevert(DecentralizedStableCoin.DecentralizedStableCoin__MustBeMoreThanZero.selector);
        dsc.burn(0);
    }

    function testBurnRevertsIfAmountExceedsBalance() public {
        dsc.mint(address(this), 1 ether);
        vm.expectRevert(DecentralizedStableCoin.DecentralizedStableCoin__BurnAmountExceedsBalance.selector);
        dsc.burn(2 ether);
    }

    function testNonOwnerCannotBurn() public {
        dsc.mint(USER, 1 ether);
        vm.prank(USER);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, USER));
        dsc.burn(1 ether);
    }
}

