// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title Blockchain Lottery
/// @author Muhammad Sharjeel Ahmed
/// @notice A simple on-chain lottery. Players buy tickets with ETH, and the
///         owner draws one random winner who receives the whole prize pool.
/// @dev Each ticket is one entry in the `players` array, so buying more
///      tickets increases a player's chance of winning.
contract Lottery {
    /*//////////////////////////////////////////////////////////////
                                ERRORS
    //////////////////////////////////////////////////////////////*/

    error Lottery__NotOwner();
    error Lottery__WrongTicketPrice(uint256 sent, uint256 required);
    error Lottery__NoPlayers();
    error Lottery__PrizeTransferFailed();
    error Lottery__UseEnterFunction();

    /*//////////////////////////////////////////////////////////////
                                EVENTS
    //////////////////////////////////////////////////////////////*/

    event TicketPurchased(address indexed player, uint256 indexed round);
    event WinnerPicked(address indexed winner, uint256 prize, uint256 indexed round);

    /*//////////////////////////////////////////////////////////////
                            STATE VARIABLES
    //////////////////////////////////////////////////////////////*/

    address public immutable owner;
    uint256 public immutable ticketPrice;

    /// @notice One entry per ticket. The same address can appear many times.
    address[] public players;

    /// @notice Winner of the most recent draw (address(0) before round 1 ends).
    address public recentWinner;

    /// @notice Current lottery round. Starts at 1 and increases after each draw.
    uint256 public lotteryId;

    /*//////////////////////////////////////////////////////////////
                                MODIFIERS
    //////////////////////////////////////////////////////////////*/

    modifier onlyOwner() {
        if (msg.sender != owner) revert Lottery__NotOwner();
        _;
    }

    /*//////////////////////////////////////////////////////////////
                              CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    /// @param _ticketPrice Price of one ticket in wei (e.g. 0.01 ether).
    constructor(uint256 _ticketPrice) {
        owner = msg.sender;
        ticketPrice = _ticketPrice;
        lotteryId = 1;
    }

    /*//////////////////////////////////////////////////////////////
                            EXTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /// @notice Buy one ticket. Send exactly `ticketPrice` wei.
    /// @dev Call this multiple times to buy multiple tickets.
    function enter() external payable {
        if (msg.value != ticketPrice) {
            revert Lottery__WrongTicketPrice(msg.value, ticketPrice);
        }
        players.push(msg.sender);
        emit TicketPurchased(msg.sender, lotteryId);
    }

    /// @notice Draw a winner and send them the entire prize pool.
    /// @dev Only the owner can draw. State is reset BEFORE the payout
    ///      (checks-effects-interactions), which makes this reentrancy-safe.
    function pickWinner() external onlyOwner {
        if (players.length == 0) revert Lottery__NoPlayers();

        // Pseudo-random index.
        // WARNING: block.prevrandao / block.timestamp randomness can be
        // influenced by validators and is NOT safe for a real-money lottery.
        // For production, use Chainlink VRF (verifiable randomness) instead.
        uint256 randomIndex =
            uint256(keccak256(abi.encodePacked(block.prevrandao, block.timestamp, players.length)))
                % players.length;

        address winner = players[randomIndex];
        uint256 prize = address(this).balance;
        uint256 round = lotteryId;

        // Effects first: reset the round before sending any ETH.
        recentWinner = winner;
        lotteryId = round + 1;
        delete players;

        emit WinnerPicked(winner, prize, round);

        // Interaction last.
        (bool success,) = winner.call{value: prize}("");
        if (!success) revert Lottery__PrizeTransferFailed();
    }

    /// @notice Plain ETH transfers are rejected so the prize pool accounting
    ///         always matches the tickets sold. Use enter() to play.
    receive() external payable {
        revert Lottery__UseEnterFunction();
    }

    fallback() external payable {
        revert Lottery__UseEnterFunction();
    }

    /*//////////////////////////////////////////////////////////////
                                GETTERS
    //////////////////////////////////////////////////////////////*/

    /// @notice All ticket entries of the current round (duplicates included).
    function getPlayers() external view returns (address[] memory) {
        return players;
    }

    /// @notice Total ETH held for the current round's winner.
    function getPrizePool() external view returns (uint256) {
        return address(this).balance;
    }

    /// @notice Number of tickets sold in the current round.
    function playerCount() external view returns (uint256) {
        return players.length;
    }

    /// @notice How many tickets one address holds in the current round.
    function ticketsOf(address player) external view returns (uint256 count) {
        for (uint256 i = 0; i < players.length; i++) {
            if (players[i] == player) count++;
        }
    }
}
