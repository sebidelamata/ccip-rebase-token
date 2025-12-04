// SPDX-License-Identifier: SEE LICENSE IN LICENSE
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

interface IRebaseToken{

    function mint(address _to, uint256 _amount, uint256 _interestRate) external; 
    function burn(address _from, uint256 _amount) external;
    function balanceOf(address _user) external view returns(uint256);
    function getUserInterestRate(address _user) external view returns(uint256);
    function getInterestRate() external view returns(uint256);
    function grantMintAndBurnRole(address _newMinterBurner) external;

}