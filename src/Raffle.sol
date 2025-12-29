// Layout of the contract file:
// version
// imports
// errors
// interfaces, libraries, contract

// Inside Contract:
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
// view & pure functions

// All function should be in CEI(Checks Effects and Interactions) format

//SPDX-License-Identifier:MIT

pragma solidity ^0.8.19;

import {VRFConsumerBaseV2Plus} from "lib/chainlink-brownie-contracts/contracts/src/v0.8/vrf/dev/VRFConsumerBaseV2Plus.sol";
import {VRFV2PlusClient} from "@chainlink/contracts/src/v0.8/vrf/dev/libraries/VRFV2PlusClient.sol";
import {AutomationCompatibleInterface} from "@chainlink/contracts/src/v0.8/automation/AutomationCompatible.sol";

/**
 * @title A sample Raffle contract
 * @author Vineet
 * @notice This contract is for creating a sample raffle
 * @dev Implements Chainlink VRFv2.5
 */
contract Raffle is VRFConsumerBaseV2Plus,AutomationCompatibleInterface {
    /* Errors */
    error Raffle__NotEnoughETHSent();
    error Raffle_NotAcceptingPlayers();
    error Raffle__NotEnoughTimeHasPassed();
    error Raffle__NotAbleToSendMoneyToWinner();
    error Raffle__UpkeepNotNeeded(uint256 balance,uint256 length, uint256 state);

    /* Type Declarations */
    enum RaffleState{
        OPEN,
        CALCULATING
    }

    /* State Variables */
    uint16 private constant REQUEST_CONFIRMATIONS=3;
    uint256 private immutable i_entranceFee;
    uint256 private immutable i_interval;
    bytes32 private immutable i_keyHash;
    uint256 private immutable i_subscriptionId;
    uint32 private immutable i_callbackGasLimit;
    address payable[] private s_players;
    uint256 private s_lastTimeStamp;
    RaffleState private s_raffleState;

    /* Events */
    event RaffleEntered(address indexed player);
    event WinnerPicked(address indexed winner);

    constructor(
        uint256 entranceFee,
        uint256 interval,
        address vrfCoordinator,
        bytes32 gasLane,
        uint256 subscriptionId,
        uint32 callbackGasLimit
    ) VRFConsumerBaseV2Plus(vrfCoordinator) {
        i_entranceFee = entranceFee;
        i_interval = interval;
        i_keyHash = gasLane;
        i_subscriptionId = subscriptionId;
        i_callbackGasLimit = callbackGasLimit;
        
        s_lastTimeStamp = block.timestamp;
        s_raffleState=RaffleState.OPEN;
    }

    function enterRaffle() external payable {
        // require(msg.value>=i_entranceFee,"Please send minimum entrance fee to enter the pool");
        if (msg.value < i_entranceFee) {
            revert Raffle__NotEnoughETHSent();
        }

        if(s_raffleState!=RaffleState.OPEN){
            revert Raffle_NotAcceptingPlayers();
        }
        s_players.push(payable(msg.sender));
        emit RaffleEntered(msg.sender);
    }


    /**
     * @dev This is the fucntion that the Chainlink nodes will call to see if the lottery is ready to have a winner picked.
     * @param -ignored 
     * @return upkeepNeeded Tells if performUpKeep function can run or not
     * @return -ignored
     */
    function checkUpkeep(bytes memory) public view override returns(bool upkeepNeeded,bytes memory){
        bool timeHasPassed=((block.timestamp - s_lastTimeStamp) < i_interval);
        bool isOpen=RaffleState.OPEN==s_raffleState;
        bool hasBalance=address(this).balance>0;
        bool hasPlayers=s_players.length>0;

        upkeepNeeded=timeHasPassed && isOpen && hasBalance && hasPlayers;
        return(upkeepNeeded,hex"");
    }

    function performUpkeep(bytes calldata )external override {

        (bool upkeepNeeded,)=checkUpkeep("");
        if(!upkeepNeeded){
            revert Raffle__UpkeepNotNeeded(address(this).balance,s_players.length,uint256(s_raffleState));
        }

        s_raffleState=RaffleState.CALCULATING;

        uint256 requestID = s_vrfCoordinator.requestRandomWords(
            VRFV2PlusClient.RandomWordsRequest({
                keyHash: i_keyHash,
                subId: i_subscriptionId,
                requestConfirmations: REQUEST_CONFIRMATIONS,
                callbackGasLimit: i_callbackGasLimit,
                numWords: 1,
                extraArgs: VRFV2PlusClient._argsToBytes(VRFV2PlusClient.ExtraArgsV1({nativePayment: true})) // new parameter
            })
        );
    }

    function fulfillRandomWords(uint256 requestId,uint256[] calldata randomWords) internal override{
        uint256 indexOfWinner=randomWords[0]%s_players.length;
        address payable recentWinner=s_players[indexOfWinner];

        s_raffleState=RaffleState.OPEN;
        s_players=new address payable[](0);
        s_lastTimeStamp=block.timestamp;
        emit WinnerPicked(recentWinner);

        (bool success,)=recentWinner.call{value:address(this).balance}("");
        if(!success)revert Raffle__NotAbleToSendMoneyToWinner();
   
    }

    /**
     * Getter Functions
     */
    function getEntranceFee() external view returns (uint256) {
        return i_entranceFee;
    }

    function getIntervalTime() external view returns (uint256) {
        return i_interval;
    }

    function getRaffleState() external view returns (RaffleState){
        return s_raffleState;
    }

    function getPlayer(uint256 i) external view returns (address){
        return s_players[i];
    }
}
