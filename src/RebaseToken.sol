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
* @title Rebase Token
* @author Sebi de la Mata
* @notice A crosschain ERC20 token to demonstrate rebase functionality.
* @dev the interest rate in the contract can only go down
* @notice each user will have their own interest rate base on when they mint the token
*/

//////////////////
// Imports ///////
//////////////////

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

contract RebaseToken is ERC20, Ownable, AccessControl{

    //////////////////////// 
    // Errors ////////////// 
    ////////////////////////

    error RebaseToken__InterestRateCanOnlyDecrease(uint256 interestRate, uint256 newInterestRate); 
    
    //////////////////////// 
    // State Variables ///// 
    //////////////////////// 

    // 
    // CONSTANTS
    //
    uint256 private constant PRECISION_FACTOR = 1e18;
    bytes32 private constant MINT_AND_BURN_ROLE = keccak256("MINT_AND_BURN_ROLE");

    //
    // storage vairables
    // 

    // rate per second
    uint256 private s_interestRate = 5 * PRECISION_FACTOR / 1e8; //5e10

    // keep track of individual interest rates
    mapping(address => uint256) private s_userInterestRate;
    // users last updated timestamp
    mapping(address => uint256) private s_userLastUpdatedTimestamp;

    //////////////////////// 
    // Events ////////////// 
    //////////////////////// 

    event RebaseToken__InterestRateSet(uint256 newInterestRate);

    ////////////////// 
    // Functions ///// 
    ////////////////// 

    //
    // constructor
    //

    constructor() ERC20("Rebase Token", "RBT") Ownable(msg.sender){

    }

    // 
    // external functions
    //

    function grantMintAndBurnRole(address _newMinterBurner) external onlyOwner {
        _grantRole(MINT_AND_BURN_ROLE, _newMinterBurner);
    }

    /** 
    / @notice sets a new interest rate
    / @dev new interest rate can only decrease
    / @param _newInterestRate the new interest rate to set
    */
    function setInterestRate(uint256 _newInterestRate) external onlyOwner {
        // new interest rate can only decrease
        if(_newInterestRate >= s_interestRate){
            revert RebaseToken__InterestRateCanOnlyDecrease(s_interestRate, _newInterestRate);
        }
        s_interestRate = _newInterestRate;
        emit RebaseToken__InterestRateSet(_newInterestRate);
    }

    /** 
    * @notice mints rebase tokens to a user
    * @param _to the address to mint the tokens to
    * @param _amountToMint the amount of tokens to mint
    */
    function mint(address _to, uint256 _amountToMint, uint256 _userInterestRate) external onlyRole(MINT_AND_BURN_ROLE){
        // mint any interest already accrued to the user
        _mintAccruedInterest(_to);
        // set the interest rate for the user
        s_userInterestRate[_to] = _userInterestRate;

        _mint(_to, _amountToMint);
    }

    /** 
    * @notice burns rebase tokens from a user
    * @param _from the address to burn the tokens from
    * @param _amountToBurn the amount of tokens to burn
    */
    function burn(address _from, uint256 _amountToBurn) external onlyRole(MINT_AND_BURN_ROLE){
        // mint any accrued interest
        _mintAccruedInterest(_from);
        _burn(_from, _amountToBurn);
    }

    // 
    // public functions
    //

    /**
    * @notice transfers rebase tokens from one user to another
    * @param _to the address to transfer the tokens to
    * @param _amountToTransfer the amount of tokens to transfer
    * @return bool true if the transfer was successful
    * @notice known issue; a user can deposit a small amount of tokens inittially to one waller
    * and then transfer to another wallet to get a higher interest rate
    */
    function transfer(address _to, uint256 _amountToTransfer) public override returns(bool){
        _mintAccruedInterest(msg.sender);
        _mintAccruedInterest(_to);
        if(_amountToTransfer == type(uint256).max){
            _amountToTransfer = balanceOf(msg.sender);
        }
        if(balanceOf(_to) == 0){
            s_userInterestRate[_to] = s_userInterestRate[msg.sender];
        }
        return super.transfer(_to, _amountToTransfer);
    }

    /** 
    * @notice transfers rebase tokens from one user to another
    * @param _from the address to transfer the tokens from
    * @param _to the address to transfer the tokens to
    * @param _amountToTransfer the amount of tokens to transfer
    * @return bool true if the transfer was successful
    * @notice known issue; a user can deposit a small amount of tokens inittially to one waller
    * and then transfer to another wallet to get a higher interest rate
    */
    function transferFrom(address _from, address _to, uint256 _amountToTransfer) public override returns(bool){
        _mintAccruedInterest(_from);
        _mintAccruedInterest(_to);
        if(_amountToTransfer == type(uint256).max){
            _amountToTransfer = balanceOf(_from);
        }
        if(balanceOf(_to) == 0){
            s_userInterestRate[_to] = s_userInterestRate[_from];
        }
        return super.transferFrom(_from, _to, _amountToTransfer);
    }

    // 
    // internal functions
    //

    /** 
    * @notice mints any interest accrued to a user since their last update
    * @param _user the user to mint the interest to
    */
    function _mintAccruedInterest(address _user) internal {
        // 1. find their current balance of rebase tokensv => principal
        uint256 previousPrincipalBalance = super.balanceOf(_user);
        // 2. calculate current balance including any interest
        uint256 currentBalance = balanceOf(_user);
        // 3. calculate the number of tokens that need to be minted to the user (2 - 1)
        uint256 balanceIncrease = currentBalance - previousPrincipalBalance;
        // set the users last updated timestamp
        s_userLastUpdatedTimestamp[_user] = block.timestamp;
        // mint 3 amount to user
        _mint(_user, balanceIncrease);
    }

    /** 
    * @notice calculates the interest accrued since the last update for a user
    * @param _user the user to calculate the interest for
    * @return linearInterest interest accrued since the last update
    */
    function _calculateInteterestSinceLastUpdate(address _user) internal view returns(uint256 linearInterest) {
        // we need to calculate the interest that has accumulated since the last update
        // this is going to be linear growth over time
        // principalAmount + principalAmount * user interest rate * time ekapsed
        // OR
        // principalAmount* (1 + 1 * user interest rate * time eleapsed)
        // (we will substitute 1 with PRECISION_FACTOR to avoid floating point issues)
        // 1. calculate the time since the last update
        uint256 timeElapsed = block.timestamp - s_userLastUpdatedTimestamp[_user];
        // 2. calculate the interest that has accumulated since the last update
        linearInterest = PRECISION_FACTOR + (s_userInterestRate[_user] * timeElapsed); 
    }

    // 
    // external & public view & pure functions
    //

    /** 
    * @notice gets the current interest rate
    * @return the current interest rate
    */
    function getInterestRate() external view returns(uint256){
        return s_interestRate;
    }

    /** 
    * @notice gets the interest rate of a user
    * @param _user the user to get the interest rate of
    * @return the interest rate of the user
    */
    function getUserInterestRate(address _user) external view returns(uint256){
        return s_userInterestRate[_user];
    }

    /** 
    * @notice gets the last updated timestamp of a user
    * @param _user the user to get the last updated timestamp of
    * @return the last updated timestamp of the user
    */
    function getUserLastUpdatedTimestamp(address _user) external view returns(uint256){
        return s_userLastUpdatedTimestamp[_user];
    }

    /** 
    * @notice calculates the balance of the user plus any interest accrued since the last update
    * @param _user the user to calculate the balance for
    * @return the balance of the user plus any interest accrued since the last update
    */
    function balanceOf(address _user) public view override returns(uint256){
        // get the current principal balance (number of tokens that have actually been minted to the user)
        // multiply the principal balance by the interest that has accumulated for the user 
        // since the time it was last updates
        return super.balanceOf(_user) * _calculateInteterestSinceLastUpdate(_user) / PRECISION_FACTOR;

    }

    /** 
    * @notice gets the principal balance of a user (the balance without any interest)
    * @param _user the user to get the principal balance of
    * @return the principal balance of the user
    */
    function getprincipalBalanceOf(address _user) external view returns(uint256){
        return super.balanceOf(_user);
    }
}