//SPDX-License-Identifier:MIT
pragma solidity ^0.8.24;

import {IERC20, SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {MerkleProof} from "@openzeppelin/contracts/utils/cryptography/MerkleProof.sol";
import {EIP712} from "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import {SignatureChecker} from "@openzeppelin/contracts/utils/cryptography/SignatureChecker.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {MessageHashUtils} from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

/**
 * @title Merkle Airdrop - Airdrop tokens to users who can prove they are in a merkle tree
 * @author AbdulWadood
 */
contract MerkleAirdrop is EIP712 {
    using SafeERC20 for IERC20; // Prevent sending tokens to recipients who can’t receive

    error MerkleAirdrop__leafDoesNotMatch();
    error MerkleAirdrop__hasClaimed(address account);
    error MerkleAirdrop__invalidSignatur();
    bytes32 private immutable i_merkleRoot; // bytes 32 bcoz this is required to verify [the root of the Merkle tree (fixed at deploy time).]
    IERC20 private immutable i_airdropToken; //the ERC20 token being airdropped.

    mapping(address claimer => bool claimed) private s_hasClaimed; //Tracks whether an address has already claimed. Prevents multiple claims.
    event Claimed(address account, uint256 amount);

    bytes32 private constant MESSAGE_TYPEHASH =
        keccak256("AirdropClaim( address account,uint256 amount)");
    //typehash for EIP712 signatures (defining the structure of the signed data).

    struct AirdropClaim {
        address account;
        uint256 amount;
    }

    constructor(
        bytes32 merkleRoot,
        IERC20 airdropToken
    ) EIP712("MerkleAirdrop", "1") {
        i_merkleRoot = merkleRoot;
        i_airdropToken = airdropToken;
    }

    /**
     * @dev Claims the airdrop on behalf of `account`.
     *
     * - Whoever calls this function (caller) will pay the gas fee,
     *   but the tokens will always be sent to `account`.
     * - `account` and `amount` together must exist in the original Merkle tree,
     *   which is proven by providing a valid `merkleProof`.
     * - The EIP-712 signature (`v, r, s`) must be created by `account`
     *   to authorize this claim, even if someone else is calling on their behalf.
     * - Each account can only claim once — further attempts will revert.
     *
     * In short: Caller pays gas, `account` receives tokens,
     * Merkle proof ensures eligibility, and signature ensures consent.
     */
    //Main function: lets anyone call claim on behalf of account, if they have a valid proof + signature.
    function claim(
        //anyone can call on behalf of others adrs(means others has to pay gas prize and callers gets the airdrop)
        // we can change account to msg.sender (only callers adrs can pay gas price for his own)
        // but we want others to csll the function by other's adrd
        //but we need to give an function to ask permission(SIGNATURE)  [ something like that :)]
        address account,
        uint256 amount,
        bytes32[] calldata merkleProof, //how to provide this??
        uint8 v,
        bytes32 r, //so we gave them signature (from vrs)
        bytes32 s
    ) external {
        if (s_hasClaimed[account]) {
            revert MerkleAirdrop__hasClaimed(account);
        }

        if (
            !_isValidSignature(
                account,
                getMessageHash(account, amount),
                v,
                r,
                s
            )
        ) {
            revert MerkleAirdrop__invalidSignatur(); //Verifies signature — ensures the account really consented.
        }
        //calculate using the account and amount , the hash-> the leaf node
        bytes32 leaf = keccak256(
            bytes.concat(keccak256(abi.encode(account, amount)))
        ); // why double keccak?  [(Double keccak is used for compatibility with how OpenZeppelin encodes proofs.)]

        // now to compare(verify) it to already existing one in merkleProod.sol(import it)
        bool success = MerkleProof.verify(merkleProof, i_merkleRoot, leaf);
        //Verifies that the leaf is inside the Merkle tree (proof provided).
        if (!success) {
            revert MerkleAirdrop__leafDoesNotMatch();
        }
        //// track who has already claimed(it is one time claiming only)
        s_hasClaimed[account] = true;
        //above emit bcoz...
        //It creates a window for reentrancy attacks, where the external call could loop back into
        //the function before the state is updated, potentially allowing multiple actions.
        emit Claimed(account, amount);
        // transfer the tokens
        //i_airdropToken.transfer(account,amount); //(if account doesnot recieves this token it doesnt revert so we will use safetransfer)

        i_airdropToken.safeTransfer(account, amount); // Transfers tokens to claimant.
    }

    function getMessageHash(
        address account,
        uint256 amount
    ) public view returns (bytes32) {
        //Builds an EIP712 digest that the account signs off-chain
        // This ensures signatures are structured and replay-resistant.
        return
            _hashTypedDataV4(
                keccak256(
                    abi.encode(
                        MESSAGE_TYPEHASH,
                        AirdropClaim({account: account, amount: amount})
                    )
                )
            );
    }

    // verify whether the recovered signer is the expected signer/the account to airdrop tokens for
    function _isValidSignature(
        //Recovers the signer from the provided signature.
        address signer,
        bytes32 digest,
        uint8 _v,
        bytes32 _r,
        bytes32 _s
    ) internal pure returns (bool) {
        // could also use SignatureChecker.isValidSignatureNow(signer, digest, signature)
        (
            address actualSigner /*ECDSA.RecoverError recoverError*/ /*bytes32 signatureLength*/,
            ,

        ) = ECDSA.tryRecover(digest, _v, _r, _s);
        return (actualSigner == signer);
    }
}
