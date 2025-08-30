// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MerkleAirdrop} from "../src/MerkleAirdrop.sol";
import {BagelToken} from "../src/BagelToken.sol";
import {Test} from "forge-std/Test.sol";
import {console} from "forge-std/console.sol";
import {DeployMerkleAirdrop} from "../script/DeployMerkleAirdrop.s.sol";
import {ZkSyncChainChecker} from "foundry-devops/src/ZkSyncChainChecker.sol";

contract MerkleAirdropTest is ZkSyncChainChecker, Test {
    MerkleAirdrop airdrop;
    BagelToken token;

    uint256 amountToCollect = (25 * 1e18); // 25.000000
    uint256 amountToSend = amountToCollect * 4;

    bytes32 proofOne =
        0x0fd7c981d39bece61f7499702bf59b3114a90e66b51ba2c53abdf7b62986c00a;
    bytes32 proofTwo =
        0xe5ebd1e1b5a5478a944ecab36a9a954ac3b6b8216875f6524caa7a1d87096576;
    bytes32[] proof = [proofOne, proofTwo];
    bytes32 public ROOT =
        0xaa5d581231e596618465a56aa0f5870ba6e20785fe436d5bfb82b08662ccc7c4;
    address user;
    uint256 userPrivateKey;
    address gasPayer;

    function setUp() public {
        if (isZkSyncChain()) {
            //why failing !isZkSyncChain
            DeployMerkleAirdrop deployer = new DeployMerkleAirdrop();
            (airdrop, token) = deployer.deployMerkleAirdrop();
        } else {
            token = new BagelToken();
            airdrop = new MerkleAirdrop(ROOT, token);

            token.mint(address(airdrop), amountToSend); //what do they do? //Mints 100 BAGEL tokens to the MerkleAirdrop contract address.
            //token.approve(address(airdrop), 100 ether); /// what do they do?// approve it to spend (This is actually useless in this case, because the airdrop already owns those tokens.)

            (user, userPrivateKey) = makeAddrAndKey("user");
            gasPayer = makeAddr("gasPayer");
        }
    }

    // function setUp() public {
    //     token = new BagelToken();
    //     airdrop = new MerkleAirdrop(ROOT, token);
    //     token.mint(token.owner(), amounttosend); // Creates tokens in the owner’s wallet (probably address(this) in tests).
    //     token.transfer(airdrop, amounttosend); // Moves them from the owner’s wallet to the airdrop contract’s balance.
    //     (user, userPrivateKey) = makeAddrAndKey("user");
    // }

    function testUserCanClaim() public {
        uint256 startingbalance = token.balanceOf(user);
        bytes32 digest = airdrop.getMessageHash(user, amountToCollect);
        // get the signature
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(userPrivateKey, digest);
        //Produces (v, r, s) signature components.

        vm.prank(gasPayer); // gasPayers claim using the signed msg
        airdrop.claim(user, amountToCollect, proof, v, r, s);

        uint256 endBalance = token.balanceOf(user);

        assertEq(endBalance - startingbalance, amountToCollect);
    }
}
