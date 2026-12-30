// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {Lottery} from "../src/Lottery.sol";

contract LotteryTest is Test {
    Lottery internal lottery;

    address internal owner = makeAddr("owner");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal carol = makeAddr("carol");

    uint256 internal constant TICKET_PRICE = 0.01 ether;

    event TicketPurchased(address indexed player, uint256 indexed round);
    event WinnerPicked(address indexed winner, uint256 prize, uint256 indexed round);

    function setUp() public {
        vm.prank(owner);
        lottery = new Lottery(TICKET_PRICE);

        vm.deal(alice, 10 ether);
        vm.deal(bob, 10 ether);
        vm.deal(carol, 10 ether);
    }

    function _enter(address player) internal {
        vm.prank(player);
        lottery.enter{value: TICKET_PRICE}();
    }

    /*//////////////////////////////////////////////////////////////
                                SETUP
    //////////////////////////////////////////////////////////////*/

    function test_OwnerAndTicketPriceSet() public view {
        assertEq(lottery.owner(), owner);
        assertEq(lottery.ticketPrice(), TICKET_PRICE);
        assertEq(lottery.lotteryId(), 1);
        assertEq(lottery.recentWinner(), address(0));
    }

    /*//////////////////////////////////////////////////////////////
                                ENTERING
    //////////////////////////////////////////////////////////////*/

    function test_EnterWithExactPrice() public {
        _enter(alice);
        assertEq(lottery.playerCount(), 1);
        assertEq(lottery.players(0), alice);
        assertEq(lottery.getPrizePool(), TICKET_PRICE);
    }

    function test_EnterEmitsTicketPurchased() public {
        vm.expectEmit(true, true, false, false);
        emit TicketPurchased(alice, 1);
        _enter(alice);
    }

    function test_EnterWithTooLittleReverts() public {
        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(
                Lottery.Lottery__WrongTicketPrice.selector, TICKET_PRICE - 1, TICKET_PRICE
            )
        );
        lottery.enter{value: TICKET_PRICE - 1}();
    }

    function test_EnterWithTooMuchReverts() public {
        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(
                Lottery.Lottery__WrongTicketPrice.selector, TICKET_PRICE + 1, TICKET_PRICE
            )
        );
        lottery.enter{value: TICKET_PRICE + 1}();
    }

    function test_MultipleTicketsAllowed() public {
        _enter(alice);
        _enter(alice);
        _enter(alice);

        assertEq(lottery.playerCount(), 3);
        assertEq(lottery.ticketsOf(alice), 3);
        assertEq(lottery.ticketsOf(bob), 0);
    }

    function test_PrizePoolGrowsWithEveryTicket() public {
        _enter(alice);
        _enter(bob);
        _enter(carol);
        _enter(alice);

        assertEq(lottery.getPrizePool(), 4 * TICKET_PRICE);
        assertEq(lottery.getPlayers().length, 4);
    }

    function test_PlainEthTransferReverts() public {
        vm.prank(alice);
        (bool success,) = address(lottery).call{value: TICKET_PRICE}("");
        assertFalse(success);
        assertEq(lottery.getPrizePool(), 0);
    }

    /*//////////////////////////////////////////////////////////////
                              PICKING WINNER
    //////////////////////////////////////////////////////////////*/

    function test_NonOwnerCannotPickWinner() public {
        _enter(alice);
        vm.prank(alice);
        vm.expectRevert(Lottery.Lottery__NotOwner.selector);
        lottery.pickWinner();
    }

    function test_PickWinnerWithNoPlayersReverts() public {
        vm.prank(owner);
        vm.expectRevert(Lottery.Lottery__NoPlayers.selector);
        lottery.pickWinner();
    }

    function test_SinglePlayerAlwaysWinsFullPool() public {
        _enter(alice);
        uint256 balanceBefore = alice.balance;

        vm.prank(owner);
        lottery.pickWinner();

        assertEq(alice.balance, balanceBefore + TICKET_PRICE);
        assertEq(lottery.getPrizePool(), 0);
        assertEq(lottery.recentWinner(), alice);
    }

    function test_WinnerReceivesEntirePrizePool() public {
        _enter(alice);
        _enter(bob);
        _enter(carol);

        uint256 aliceBefore = alice.balance;
        uint256 bobBefore = bob.balance;
        uint256 carolBefore = carol.balance;

        vm.prank(owner);
        lottery.pickWinner();

        address winner = lottery.recentWinner();
        assertTrue(winner == alice || winner == bob || winner == carol);

        // Exactly one player gained the whole pool; the others gained nothing.
        uint256 totalGained = (alice.balance - aliceBefore) + (bob.balance - bobBefore)
            + (carol.balance - carolBefore);
        assertEq(totalGained, 3 * TICKET_PRICE);
        assertEq(lottery.getPrizePool(), 0);
    }

    function test_PlayersResetAfterDraw() public {
        _enter(alice);
        _enter(bob);

        vm.prank(owner);
        lottery.pickWinner();

        assertEq(lottery.playerCount(), 0);
        assertEq(lottery.getPlayers().length, 0);
        assertEq(lottery.ticketsOf(alice), 0);
    }

    function test_RoundIncrementsAfterDraw() public {
        assertEq(lottery.lotteryId(), 1);
        _enter(alice);

        vm.prank(owner);
        lottery.pickWinner();

        assertEq(lottery.lotteryId(), 2);
    }

    function test_PickWinnerEmitsEvent() public {
        _enter(alice);

        vm.expectEmit(true, true, false, true);
        emit WinnerPicked(alice, TICKET_PRICE, 1);

        vm.prank(owner);
        lottery.pickWinner();
    }

    function test_SecondRoundWorks() public {
        // Round 1
        _enter(alice);
        vm.prank(owner);
        lottery.pickWinner();
        assertEq(lottery.recentWinner(), alice);

        // Round 2 with different players
        _enter(bob);
        _enter(bob);
        assertEq(lottery.playerCount(), 2);
        assertEq(lottery.getPrizePool(), 2 * TICKET_PRICE);

        uint256 bobBefore = bob.balance;
        vm.prank(owner);
        lottery.pickWinner();

        assertEq(lottery.recentWinner(), bob);
        assertEq(bob.balance, bobBefore + 2 * TICKET_PRICE);
        assertEq(lottery.lotteryId(), 3);
    }

    function testFuzz_WinnerIsAlwaysAPlayer(uint8 ticketCount) public {
        uint256 count = bound(ticketCount, 1, 20);
        address[] memory entrants = new address[](count);

        for (uint256 i = 0; i < count; i++) {
            address player = makeAddr(string(abi.encodePacked("player", i)));
            vm.deal(player, 1 ether);
            entrants[i] = player;
            _enter(player);
        }

        vm.prank(owner);
        lottery.pickWinner();

        address winner = lottery.recentWinner();
        bool found = false;
        for (uint256 i = 0; i < count; i++) {
            if (entrants[i] == winner) found = true;
        }
        assertTrue(found);
        assertEq(lottery.getPrizePool(), 0);
    }
}
