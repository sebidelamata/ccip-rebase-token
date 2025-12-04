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

/** 
* @title Rebase Token Vault
* @author Sebi de la Mata
* @notice A vault to manage deposits and redemptions for eth to rebase token.
*/

//////////////////
// Imports ///////
//////////////////

import {IRebaseToken} from "./interfaces/IRebaseToken.sol";

contract Vault {
    // we need to pass the token address to the constructor so we can mint and burn tokens
    // create a deposit function that allows users to deposit ETH into the vault
    // create a redeem function that allows users to burn tokens nd withdraw ETH from the vault

    //////////////////
    // Errors ////////
    //////////////////

    error Vault_RedeemFailed();

    //////////////////////// 
    // State Variables ///// 
    //////////////////////// 

    // 
    // Immutables
    //
    IRebaseToken private immutable i_rebaseTokenAddress;

    //////////////////////// 
    // Events ////////////// 
    ////////////////////////

    event Vault__Deposit(address indexed user, uint256 amount);
    event Vault__Redeem(address indexed user, uint256 amount);

    ////////////////// 
    // Functions ///// 
    ////////////////// 

    //
    // constructor
    //

    constructor(IRebaseToken _rebaseTokenAddress) {
        // set the rebase token address
        i_rebaseTokenAddress = _rebaseTokenAddress;
    }

    // 
    // receive fallback function
    //

    /**
     * @notice receive function to accept ETH deposits
     */
    receive() external payable {}

    // 
    // other fallback functions
    //

    /**
     * @notice fallback function to accept ETH deposits
     */
    function deposit() external payable {
        // get user interest rate
        uint256 interestRate = i_rebaseTokenAddress.getInterestRate();
        // we the need to use the amount of ETH sent by the user to mint that amount of tokens to the user
        i_rebaseTokenAddress.mint(msg.sender, msg.value, interestRate);
        emit Vault__Deposit(msg.sender, msg.value);
    }

    /**
     * @notice redeems rebase tokens for ETH
     * @param _amount the amount of rebase tokens to redeem
     */
    function redeem(uint256 _amount) external {
         // if they call uint256 max they withdraw everything including dust
        if(_amount == type(uint256).max){
            _amount = i_rebaseTokenAddress.balanceOf(msg.sender);
        }
        // burn the users tokens,
        // then send them the eth
        i_rebaseTokenAddress.burn(msg.sender, _amount);
        (bool success,) = payable(msg.sender).call{value: _amount}("");
        if(!success){
            revert Vault_RedeemFailed();
        }
        emit Vault__Redeem(msg.sender, _amount);
    }

    // 
    // external & public view & pure functions
    //

    /** 
    * @notice gets the rebase token address
    * @return address the rebase token address
    */
    function getRebaseTokenAddress() external view returns(address){
        return address(i_rebaseTokenAddress);
    }
}