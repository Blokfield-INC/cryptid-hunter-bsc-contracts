// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";

contract PointRedeemer is Ownable, EIP712, ReentrancyGuard, Pausable {
    using SafeERC20 for IERC20;

    uint256 public constant BPS_DENOMINATOR = 10_000;

    bytes32 private constant CLAIM_TYPEHASH =
        keccak256(
            "Claim(address user,uint256 pointsToBurn,uint256 tokenAmount,uint256 deadline,bytes32 claimId)"
        );

    IERC20 public immutable rewardToken;
    address public authorizedSigner;
    address public feeRecipient;

    uint256 public rateNumerator = 1;
    uint256 public rateDenominator = 1;

    uint256 public minimumWithdraw;
    uint256 public withdrawFeeBps; // 100 = %1

    mapping(bytes32 => bool) public usedClaimIds;

    struct Claim {
        address user;
        uint256 pointsToBurn;
        uint256 tokenAmount;
        uint256 deadline;
        bytes32 claimId;
    }

    event SignerUpdated(address indexed oldSigner, address indexed newSigner);

    event ConversionRateUpdated(
        uint256 oldNumerator,
        uint256 oldDenominator,
        uint256 newNumerator,
        uint256 newDenominator
    );

    event MinimumWithdrawUpdated(
        uint256 oldMinimumWithdraw,
        uint256 newMinimumWithdraw
    );

    event WithdrawFeeUpdated(
        uint256 oldWithdrawFeeBps,
        uint256 newWithdrawFeeBps
    );

    event FeeRecipientUpdated(
        address indexed oldFeeRecipient,
        address indexed newFeeRecipient
    );

    event PointsRedeemed(
        address indexed user,
        uint256 pointsBurned,
        uint256 grossTokenAmount,
        uint256 feeAmount,
        uint256 netTokenAmount,
        bytes32 indexed claimId
    );

    event RescueERC20(address indexed token, address indexed to, uint256 amount);
    event RescueNative(address indexed to, uint256 amount);

    constructor(
        address initialOwner,
        address rewardToken_,
        address signer_,
        address feeRecipient_,
        uint256 minimumWithdraw_,
        uint256 withdrawFeeBps_
    ) Ownable(initialOwner) EIP712("PointRedeemer", "1") {
        require(rewardToken_ != address(0), "rewardToken=0");
        require(signer_ != address(0), "signer=0");
        require(feeRecipient_ != address(0), "feeRecipient=0");
        require(withdrawFeeBps_ <= BPS_DENOMINATOR, "fee too high");

        rewardToken = IERC20(rewardToken_);
        authorizedSigner = signer_;
        feeRecipient = feeRecipient_;
        minimumWithdraw = minimumWithdraw_;
        withdrawFeeBps = withdrawFeeBps_;
    }

    receive() external payable {}

    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    function setAuthorizedSigner(address newSigner) external onlyOwner {
        require(newSigner != address(0), "signer=0");
        address oldSigner = authorizedSigner;
        authorizedSigner = newSigner;
        emit SignerUpdated(oldSigner, newSigner);
    }

    function setFeeRecipient(address newFeeRecipient) external onlyOwner {
        require(newFeeRecipient != address(0), "feeRecipient=0");
        address oldFeeRecipient = feeRecipient;
        feeRecipient = newFeeRecipient;
        emit FeeRecipientUpdated(oldFeeRecipient, newFeeRecipient);
    }

    function setMinimumWithdraw(uint256 newMinimumWithdraw) external onlyOwner {
        uint256 oldMinimumWithdraw = minimumWithdraw;
        minimumWithdraw = newMinimumWithdraw;
        emit MinimumWithdrawUpdated(oldMinimumWithdraw, newMinimumWithdraw);
    }

    function setWithdrawFeeBps(uint256 newWithdrawFeeBps) external onlyOwner {
        require(newWithdrawFeeBps <= BPS_DENOMINATOR, "fee too high");
        uint256 oldWithdrawFeeBps = withdrawFeeBps;
        withdrawFeeBps = newWithdrawFeeBps;
        emit WithdrawFeeUpdated(oldWithdrawFeeBps, newWithdrawFeeBps);
    }

    function setConversionRate(
        uint256 newNumerator,
        uint256 newDenominator
    ) external onlyOwner {
        require(newNumerator > 0, "num=0");
        require(newDenominator > 0, "den=0");

        uint256 oldNumerator = rateNumerator;
        uint256 oldDenominator = rateDenominator;

        rateNumerator = newNumerator;
        rateDenominator = newDenominator;

        emit ConversionRateUpdated(
            oldNumerator,
            oldDenominator,
            newNumerator,
            newDenominator
        );
    }

    function redeem(
        Claim calldata c,
        bytes calldata signature
    ) external nonReentrant whenNotPaused {
        require(msg.sender == c.user, "not user");
        require(block.timestamp <= c.deadline, "claim expired");
        require(!usedClaimIds[c.claimId], "claim used");
        require(c.pointsToBurn > 0, "points=0");

        bytes32 digest = _hashTypedDataV4(_hashClaim(c));
        address recovered = ECDSA.recover(digest, signature);
        require(recovered == authorizedSigner, "bad signature");

        uint256 grossTokenAmount = previewTokenAmount(c.pointsToBurn);
        require(c.tokenAmount == grossTokenAmount, "amount mismatch");
        require(grossTokenAmount >= minimumWithdraw, "below minimum withdraw");

        uint256 feeAmount = _calculateWithdrawFee(grossTokenAmount);
        uint256 netTokenAmount = grossTokenAmount - feeAmount;

        require(
            rewardToken.balanceOf(address(this)) >= grossTokenAmount,
            "insufficient reward balance"
        );

        usedClaimIds[c.claimId] = true;

        if (feeAmount > 0) {
            rewardToken.safeTransfer(feeRecipient, feeAmount);
        }

        rewardToken.safeTransfer(c.user, netTokenAmount);

        emit PointsRedeemed(
            c.user,
            c.pointsToBurn,
            grossTokenAmount,
            feeAmount,
            netTokenAmount,
            c.claimId
        );
    }

    function previewTokenAmount(uint256 pointsToBurn) public view returns (uint256) {
        return (pointsToBurn * rateNumerator) / rateDenominator;
    }

    function previewRedeem(
        uint256 pointsToBurn
    )
        external
        view
        returns (
            uint256 grossTokenAmount,
            uint256 feeAmount,
            uint256 netTokenAmount,
            bool meetsMinimumWithdraw
        )
    {
        grossTokenAmount = previewTokenAmount(pointsToBurn);
        feeAmount = _calculateWithdrawFee(grossTokenAmount);
        netTokenAmount = grossTokenAmount - feeAmount;
        meetsMinimumWithdraw = grossTokenAmount >= minimumWithdraw;
    }

    function claimDigest(Claim calldata c) external view returns (bytes32) {
        return _hashTypedDataV4(_hashClaim(c));
    }

    function rescueERC20(
        address token,
        address to,
        uint256 amount
    ) external onlyOwner {
        require(token != address(0), "token=0");
        require(to != address(0), "to=0");
        require(token != address(rewardToken), "cannot rescue reward token");

        IERC20(token).safeTransfer(to, amount);
        emit RescueERC20(token, to, amount);
    }

    function rescueNative(address payable to, uint256 amount) external onlyOwner {
        require(to != address(0), "to=0");

        (bool ok, ) = to.call{value: amount}("");
        require(ok, "native transfer failed");

        emit RescueNative(to, amount);
    }

    function _hashClaim(Claim calldata c) internal pure returns (bytes32) {
        return keccak256(
            abi.encode(
                CLAIM_TYPEHASH,
                c.user,
                c.pointsToBurn,
                c.tokenAmount,
                c.deadline,
                c.claimId
            )
        );
    }

    function _calculateWithdrawFee(uint256 grossTokenAmount) internal view returns (uint256) {
        if (withdrawFeeBps == 0) {
            return 0;
        }

        return (grossTokenAmount * withdrawFeeBps) / BPS_DENOMINATOR;
    }
}