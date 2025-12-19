// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {IReceiverTemplate} from "../src/IReceiverTemplate.sol";

contract FourWayLotteryConsumer is IReceiverTemplate {
    // --- Structs ---

    struct LotteryReport {
        address[4] players; // Must match current round participants
        uint8 winnerIndex; // 0–3
        uint256 roundId; // Offchain round ID
    }

    // --- State ---

    uint256 public lotteryCount;

    // Players entering the current round
    address[4] public currentPlayers;
    uint8 public playerCount;

    // Entry fee (modifiable)
    uint256 public entryFee = 0.001 ether;

    // Last recorded lottery result
    LotteryReport public latestLottery;

    // Historical results
    mapping(uint256 => LotteryReport) public lotteryHistory;

    // --- Events ---

    event PlayerEntered(address indexed player, uint256 indexed spot);
    event LotteryResultStored(
        uint256 indexed id,
        address winner,
        uint256 roundId
    );
    event PrizePaid(address indexed winner, uint256 amount);
    event RoundComplete(address[4] players, uint256 roundId);

    // --- Constructor ---
    constructor() {}

    // ------------------------------------------------------------------------
    // ENTRY LOGIC
    // ------------------------------------------------------------------------

    /// @notice Allow players to buy a spot in the current lottery round.
    function enterLottery() external payable {
        require(playerCount < 4, "Round full");
        require(msg.value == entryFee, "Incorrect entry fee");

        // Prevent same address entering multiple times
        /*for (uint8 i = 0; i < playerCount; i++) {
            require(currentPlayers[i] != msg.sender, "Already entered");
        }*/

        currentPlayers[playerCount] = msg.sender;
        playerCount++;

        emit PlayerEntered(msg.sender, playerCount - 1);

        if (playerCount == 4) {
            emit RoundComplete(currentPlayers, lotteryCount);
        }
    }

    /// @notice Reset entry list for the next round
    function _resetPlayers() internal {
        for (uint8 i = 0; i < 4; i++) {
            currentPlayers[i] = address(0);
        }
        playerCount = 0;
    }

    // ------------------------------------------------------------------------
    // REPORT PROCESSING (WINNER SELECTION)
    // Called by CRE workflow
    // ------------------------------------------------------------------------

    function _processReport(bytes calldata report) internal override {
        LotteryReport memory data = abi.decode(report, (LotteryReport));

        require(data.winnerIndex < 4, "Invalid winner index");
        require(playerCount == 4, "Not enough players in round");

        // Verify players match current round
        for (uint256 i = 0; i < 4; i++) {
            require(currentPlayers[i] == data.players[i], "Player mismatch");
        }

        // Store data
        lotteryCount++;
        lotteryHistory[lotteryCount] = data;
        latestLottery = data;

        emit LotteryResultStored(
            lotteryCount,
            data.players[data.winnerIndex],
            data.roundId
        );

        // Pay the prize
        _payoutPrize(data.players[data.winnerIndex]);

        // Prepare next round
        _resetPlayers();
    }

    // ------------------------------------------------------------------------
    // PRIZE PAYOUT
    // ------------------------------------------------------------------------

    function _payoutPrize(address winner) internal {
        uint256 prize = address(this).balance;

        (bool sent, ) = winner.call{value: prize}("");
        require(sent, "Prize transfer failed");

        emit PrizePaid(winner, prize);
    }

    // ------------------------------------------------------------------------
    // ANOMALY CHECK (Dry-run)
    // ------------------------------------------------------------------------

    function isReportAnomalous(
        LotteryReport memory prospective
    ) public view returns (bool) {
        // First result is never anomalous
        if (lotteryCount == 0) return false;

        if (prospective.winnerIndex > 3) return true;

        // Round IDs should strictly increase
        if (prospective.roundId <= latestLottery.roundId) return true;

        // Players must match currentPlayers (basic sanity check)
        for (uint256 i = 0; i < 4; i++) {
            if (prospective.players[i] != currentPlayers[i]) {
                return true;
            }
        }

        return false;
    }
}
