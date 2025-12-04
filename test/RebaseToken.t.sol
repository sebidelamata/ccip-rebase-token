// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

// Layout of Contract:
// version
// imports
// errors
// interfaces, libraries, contracts
// Type declarations
// State variables
// Events
// Modifiers
// Functions

// Layout of Functions:
// constructor
// receive function (if exists)
// fallback function (if exists)
// external
// public
// internal
// private
// internal & private view & pure functions
// external & public view & pure functions

//////////////////
// Imports ///////
//////////////////

import {RebaseToken} from "../src/RebaseToken.sol";
import {Vault} from "../src/Vault.sol";
import {IRebaseToken} from "../src/interfaces/IRebaseToken.sol";
import {Test, console} from "forge-std/Test.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";

contract RebaseTokenTest is Test {
    RebaseToken private rebaseToken;
    Vault private vault;

    address public owner = makeAddr("owner");
    address public user = makeAddr("user");
    address public userTwo = makeAddr("userTwo");


    function setUp() public {
        vm.deal(owner, 100 ether); 
        vm.startPrank(owner);
        rebaseToken = new RebaseToken(); 
        vault = new Vault(IRebaseToken(address(rebaseToken)));
        rebaseToken.grantMintAndBurnRole(address(vault));
        (bool success, ) = payable(address(vault)).call{value: 1e18}("");
        vm.stopPrank();

    }

    function addRewardsToVault(uint256 _rewardAmount) public {
        (bool success, ) = payable(address(vault)).call{value: _rewardAmount}("");
    }

    function testDepositCreatesLinearInterest(uint256 _amount) public {

        _amount = bound(_amount, 1e5, type(uint96).max);

        // deposit
        vm.startPrank(user);
        // load user wallet
        vm.deal(user, _amount);
        vault.deposit{value: _amount}();


        // check balance
        uint256 startBalance = rebaseToken.balanceOf(user);
        console.log("Starting Balance of user: ", startBalance);
        // check deposit = startbalance
        assertEq(startBalance, _amount);
        // wrp time and check balance again
        vm.warp(block.timestamp + 1 hours);
        uint256 middleBalance = rebaseToken.balanceOf(user);
        // check interest has been earned
        assertGt(middleBalance, startBalance);
        uint256 firstDiff = middleBalance - startBalance;
        // warp time again by same amount and check balance
        vm.warp(block.timestamp + 1 hours);
        uint256 endBalance = rebaseToken.balanceOf(user);
        assertGt(endBalance, middleBalance);
        uint256 secondDiff = endBalance - middleBalance;
        // check interest is linear
        assertApproxEqAbs(firstDiff, secondDiff, 1);
        vm.stopPrank();
    }

    function testCanRedeemStraightAway(uint256 _amount) public {
        _amount = bound(_amount, 1e5, type(uint96).max);

        // deposit
        vm.startPrank(user);
        // load user wallet
        vm.deal(user, _amount);
        vault.deposit{value: _amount}();

        vault.redeem(type(uint256).max);
        assertEq(rebaseToken.balanceOf(user), 0);
        assertEq(_amount, address(user).balance);
        vm.stopPrank();
    }

    function testCanRedeemAfterTimePasses(uint256 _amount, uint256 _time) public {
        _amount = bound(_amount, 1e5, type(uint96).max);
        _time = bound(_time, 10000, type(uint96).max);

        // deposit
        // load user wallet
        vm.deal(user, _amount);
        vm.prank(user);
        vault.deposit{value: _amount}();

        vm.warp(block.timestamp + _time);
        uint256 balance = rebaseToken.balanceOf(user);
        vm.deal(owner, balance - _amount);
        vm.prank(owner);
        addRewardsToVault(balance - _amount);
        vm.prank(user);
        vault.redeem(type(uint256).max);
        uint256 ethBalance = address(user).balance;
        assertEq(ethBalance, balance);
        assertGt(ethBalance, _amount);

        vm.stopPrank();
    }

    function testCanTransfer(uint256 _amount, uint256 _amountToSend) public {
        _amount = bound(_amount, 1e5 + 1e5, type(uint96).max);
        _amountToSend = bound(_amountToSend, 1e5, _amount - 1e5);
        // deposit
        // load user wallet
        vm.deal(user, _amount);
        vm.prank(user);
        vault.deposit{value: _amount}();
        uint256 userInitialBalance = rebaseToken.balanceOf(user);
        uint256 userTwoInitialBalance = rebaseToken.balanceOf(userTwo);
        vm.assertEq(userInitialBalance, _amount);
        vm.assertEq(userTwoInitialBalance, 0);

        // owner reduces the interest rate
        vm.prank(owner);
        rebaseToken.setInterestRate(4e10); //2e10

        vm.prank(user);
        rebaseToken.transfer(userTwo, _amountToSend);

        uint256 userFinalBalance = rebaseToken.balanceOf(user);
        uint256 userTwoFinalBalance = rebaseToken.balanceOf(userTwo);
        vm.assertEq(userFinalBalance, userInitialBalance - _amountToSend);
        vm.assertEq(userTwoFinalBalance, _amountToSend);

        // check the user interest rates
        uint256 userInterestRate = rebaseToken.getUserInterestRate(user);
        uint256 userTwoInterestRate = rebaseToken.getUserInterestRate(userTwo);
        vm.assertEq(userInterestRate, userTwoInterestRate);
        vm.stopPrank();
    }

    function testCannotChangeInterestRateIfWeAreNotTheOwner(uint256 _interestRate) public {
        vm.startPrank(user);
        vm.expectPartialRevert(bytes4(Ownable.OwnableUnauthorizedAccount.selector));
        rebaseToken.setInterestRate(_interestRate);
        vm.stopPrank();
    }

    function testCannotCallMintIfWeAreNotTheMINTER(uint256 _amount) public {
        vm.startPrank(user);
        vm.expectPartialRevert(bytes4(IAccessControl.AccessControlUnauthorizedAccount.selector));
        rebaseToken.mint(user, _amount, rebaseToken.getInterestRate());
        vm.stopPrank();
    }

    function testCannotCallBurnIfWeAreNotTheBURNER(uint256 _amount) public {
        vm.startPrank(user);
        vm.expectPartialRevert(bytes4(IAccessControl.AccessControlUnauthorizedAccount.selector));
        rebaseToken.burn(user, _amount);
        vm.stopPrank();
    }

    function testGetPrincipalAmount(uint256 _amount, uint256 _time) public {
        _amount = bound(_amount, 1e5 + 1e5, type(uint96).max);
        _time = bound(_time, 1e5 + 1e5, type(uint96).max);
        // deposit
        // load user wallet
        vm.deal(user, _amount);
        vm.prank(user);
        vault.deposit{value: _amount}();
        uint256 principalBalance = rebaseToken.getprincipalBalanceOf(user);
        assertEq(principalBalance, _amount);

        vm.warp(block.timestamp + _time);
        uint256 principalBalanceAfter = rebaseToken.getprincipalBalanceOf(user);
        assertEq(principalBalanceAfter, _amount);

        vm.stopPrank();
    }

    function testCanGetRebaseTokenAddress() public {
        address tokenAddress = vault.getRebaseTokenAddress();
        vm.assertEq(address(rebaseToken), tokenAddress);
    }

    function testInterestRateCanOnlyDecreaseOrReverts(uint256 _interestRate) public {
        _interestRate = bound(_interestRate, rebaseToken.getInterestRate(), type(uint96).max);
        vm.prank(owner);
        vm.expectPartialRevert(bytes4(RebaseToken.RebaseToken__InterestRateCanOnlyDecrease.selector));
        rebaseToken.setInterestRate(_interestRate);
    }
}