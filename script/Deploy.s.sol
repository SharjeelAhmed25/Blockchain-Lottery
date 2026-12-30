// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {Lottery} from "../src/Lottery.sol";

/// @notice Deploys the Lottery contract with a 0.01 ether ticket price.
/// @dev Local (Anvil):
///        forge script script/Deploy.s.sol --rpc-url http://127.0.0.1:8545 \
///          --private-key <anvil-private-key> --broadcast
///      Sepolia:
///        forge script script/Deploy.s.sol --rpc-url $SEPOLIA_RPC_URL \
///          --private-key $PRIVATE_KEY --broadcast
///      Never commit a real private key. Keep it in a .env file (gitignored).
contract Deploy is Script {
    uint256 public constant TICKET_PRICE = 0.01 ether;

    function run() external returns (Lottery lottery) {
        // If PRIVATE_KEY is set in the environment, use it. Otherwise the
        // --private-key / --account flag passed to `forge script` is used.
        uint256 deployerKey = vm.envOr("PRIVATE_KEY", uint256(0));

        if (deployerKey != 0) {
            vm.startBroadcast(deployerKey);
        } else {
            vm.startBroadcast();
        }

        lottery = new Lottery(TICKET_PRICE);

        vm.stopBroadcast();

        console.log("Lottery deployed at:", address(lottery));
        console.log("Ticket price (wei):", TICKET_PRICE);
        console.log("Owner:", lottery.owner());
    }
}
