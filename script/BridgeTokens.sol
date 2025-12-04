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

//////////////////
// Imports ///////
//////////////////

import {Script} from "forge-std/Script.sol";
import {CCIPLocalSimulatorFork, Register} from "@chainlink-local/src/ccip/CCIPLocalSimulatorFork.sol";
import {RebaseToken} from "../src/RebaseToken.sol";
import {Client} from "@ccip/contracts/src/v0.8/ccip/libraries/Client.sol"; 
import {IRouterClient} from "@ccip/contracts/src/v0.8/ccip/interfaces/IRouterClient.sol";
import {IERC20} from "@ccip/contracts/src/v0.8/vendor/openzeppelin-solidity/v4.8.3/contracts/token/ERC20/IERC20.sol";

contract BridgeTokens is Script{
    function run(
        uint256 _amountToBridge,
        address _receiverAddress,
        address _routerAddress,
        address _linkTokenAddress,
        uint64 _remoteChainSelector,
        RebaseToken _localToken
    ) external {
        vm.startBroadcast();
        // struct EVMTokenAmount {
        //     address token; // token address on the local chain.
        //     uint256 amount; // Amount of tokens.
        // }
        Client.EVMTokenAmount[] memory evmTokenAmount = new Client.EVMTokenAmount[](1);
        evmTokenAmount[0] = Client.EVMTokenAmount({
            token: address(_localToken),
            amount: _amountToBridge
        });
        // If extraArgs is empty bytes, the default is 200k gas limit.
        // struct EVM2AnyMessage {
        //     bytes receiver; // abi.encode(receiver address) for dest EVM chains
        //     bytes data; // Data payload
        //     EVMTokenAmount[] tokenAmounts; // Token transfers
        //     address feeToken; // Address of feeToken. address(0) means you will send msg.value.
        //     bytes extraArgs; // Populate this with _argsToBytes(EVMExtraArgsV2)
        // }
        Client.EVM2AnyMessage memory message = Client.EVM2AnyMessage({
            receiver: abi.encode(_receiverAddress),
            data: "",
            tokenAmounts: evmTokenAmount,
            feeToken: _linkTokenAddress,
            extraArgs: Client._argsToBytes(Client.EVMExtraArgsV1({
                gasLimit: 0
            }))
        });
        uint256 fee = IRouterClient(_routerAddress).getFee(_remoteChainSelector, message);

        IERC20(_linkTokenAddress).approve(_routerAddress, fee);

        IERC20(address(_localToken)).approve(_routerAddress, _amountToBridge);
         
        IRouterClient(_routerAddress).ccipSend(_remoteChainSelector, message);

        vm.stopBroadcast();
    }
}