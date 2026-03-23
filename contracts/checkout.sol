// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";

contract ProductCheckout is Ownable, EIP712, ReentrancyGuard, Pausable {
    using SafeERC20 for IERC20;

    bytes32 private constant CART_QUOTE_TYPEHASH =
        keccak256(
            "CartQuote(address buyer,uint256 totalUsdPrice,uint256 tokenPriceUsd,uint256 tokenAmount,uint256 deadline,bytes32 quoteId)"
        );

    IERC20 public immutable paymentToken;
    uint8 public immutable paymentTokenDecimals;

    address public treasury;
    address public authorizedSigner;

    uint256 public nextProductId = 1;

    struct Product {
        string name;
        uint256 usdPrice; // 18 decimals
        bool active;
    }

    struct CartItem {
        uint256 productId;
        uint256 quantity;
    }

    struct CartQuote {
        address buyer;
        uint256 totalUsdPrice; // 18 decimals
        uint256 tokenPriceUsd; // 18 decimals
        uint256 tokenAmount;   // payment token decimals
        uint256 deadline;
        bytes32 quoteId;
    }

    mapping(uint256 => Product) public products;
    mapping(bytes32 => bool) public usedQuotes;

    event ProductAdded(
        uint256 indexed productId,
        string name,
        uint256 usdPrice,
        bool active
    );

    event ProductUpdated(
        uint256 indexed productId,
        string name,
        uint256 usdPrice,
        bool active
    );

    event TreasuryUpdated(address indexed oldTreasury, address indexed newTreasury);
    event SignerUpdated(address indexed oldSigner, address indexed newSigner);

    event CartPurchased(
        address indexed buyer,
        bytes32 indexed quoteId,
        uint256 totalUsdPrice,
        uint256 tokenPriceUsd,
        uint256 tokenAmount
    );

    event CartItemPurchased(
        bytes32 indexed quoteId,
        uint256 indexed productId,
        string productName,
        uint256 quantity,
        uint256 unitUsdPrice,
        uint256 lineUsdPrice
    );

    event RescueERC20(address indexed token, address indexed to, uint256 amount);
    event RescueNative(address indexed to, uint256 amount);

    constructor(
        address initialOwner,
        address token_,
        address treasury_,
        address signer_
    ) Ownable(initialOwner) EIP712("ProductCheckout", "1") {
        require(token_ != address(0), "token=0");
        require(treasury_ != address(0), "treasury=0");
        require(signer_ != address(0), "signer=0");

        paymentToken = IERC20(token_);
        paymentTokenDecimals = IERC20Metadata(token_).decimals();
        treasury = treasury_;
        authorizedSigner = signer_;
    }

    receive() external payable {}

    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    function addProduct(
        string calldata name,
        uint256 usdPrice
    ) external onlyOwner returns (uint256 productId) {
        require(bytes(name).length > 0, "name=empty");
        require(usdPrice > 0, "usdPrice=0");

        productId = nextProductId++;
        products[productId] = Product({
            name: name,
            usdPrice: usdPrice,
            active: true
        });

        emit ProductAdded(productId, name, usdPrice, true);
    }

    function updateProduct(
        uint256 productId,
        string calldata name,
        uint256 usdPrice,
        bool active
    ) external onlyOwner {
        require(productId > 0 && productId < nextProductId, "bad product");
        require(bytes(name).length > 0, "name=empty");
        require(usdPrice > 0, "usdPrice=0");

        Product storage p = products[productId];
        p.name = name;
        p.usdPrice = usdPrice;
        p.active = active;

        emit ProductUpdated(productId, name, usdPrice, active);
    }

    function setTreasury(address newTreasury) external onlyOwner {
        require(newTreasury != address(0), "treasury=0");
        address oldTreasury = treasury;
        treasury = newTreasury;
        emit TreasuryUpdated(oldTreasury, newTreasury);
    }

    function setAuthorizedSigner(address newSigner) external onlyOwner {
        require(newSigner != address(0), "signer=0");
        address oldSigner = authorizedSigner;
        authorizedSigner = newSigner;
        emit SignerUpdated(oldSigner, newSigner);
    }

    function buyCartWithQuote(
        CartItem[] calldata items,
        CartQuote calldata q,
        uint256 maxTokenAmount,
        bytes calldata signature
    ) external nonReentrant whenNotPaused {
        require(msg.sender == q.buyer, "not buyer");
        require(block.timestamp <= q.deadline, "quote expired");
        require(!usedQuotes[q.quoteId], "quote used");
        require(maxTokenAmount > 0, "max=0");
        require(items.length > 0, "empty cart");
        require(q.tokenPriceUsd > 0, "tokenPrice=0");

        uint256 calculatedTotalUsd = _calculateCartTotalUsd(items);
        require(calculatedTotalUsd == q.totalUsdPrice, "usd mismatch");

        uint256 expectedTokenAmount = _calculateTokenAmount(
            q.totalUsdPrice,
            q.tokenPriceUsd
        );
        require(q.tokenAmount == expectedTokenAmount, "amount mismatch");
        require(q.tokenAmount <= maxTokenAmount, "slippage");

        bytes32 digest = _hashTypedDataV4(_hashCartQuote(q));
        address recovered = ECDSA.recover(digest, signature);
        require(recovered == authorizedSigner, "bad signature");

        usedQuotes[q.quoteId] = true;

        paymentToken.safeTransferFrom(q.buyer, treasury, q.tokenAmount);

        emit CartPurchased(
            q.buyer,
            q.quoteId,
            q.totalUsdPrice,
            q.tokenPriceUsd,
            q.tokenAmount
        );

  uint256 len = items.length;
bytes32 quoteId = q.quoteId;

for (uint256 i = 0; i < len; ) {
    CartItem calldata item = items[i];
    Product memory p = products[item.productId];
    uint256 lineUsdPrice = p.usdPrice * item.quantity;

    emit CartItemPurchased(
        quoteId,
        item.productId,
        p.name,
        item.quantity,
        p.usdPrice,
        lineUsdPrice
    );

    unchecked {
        ++i;
    }
}
    }

    function previewCartTotalUsd(
        CartItem[] calldata items
    ) external view returns (uint256 totalUsdPrice) {
        return _calculateCartTotalUsd(items);
    }

    function previewCartTokenAmount(
        CartItem[] calldata items,
        uint256 tokenPriceUsd
    ) external view returns (uint256 tokenAmount) {
        require(tokenPriceUsd > 0, "tokenPrice=0");
        uint256 totalUsdPrice = _calculateCartTotalUsd(items);
        return _calculateTokenAmount(totalUsdPrice, tokenPriceUsd);
    }

    function quoteDigest(CartQuote calldata q) external view returns (bytes32) {
        return _hashTypedDataV4(_hashCartQuote(q));
    }

    function rescueERC20(
        address token,
        address to,
        uint256 amount
    ) external onlyOwner {
        require(token != address(0), "token=0");
        require(to != address(0), "to=0");

        IERC20(token).safeTransfer(to, amount);
        emit RescueERC20(token, to, amount);
    }

    function rescueNative(address payable to, uint256 amount) external onlyOwner {
        require(to != address(0), "to=0");

        (bool ok, ) = to.call{value: amount}("");
        require(ok, "native transfer failed");

        emit RescueNative(to, amount);
    }

    function _hashCartQuote(CartQuote calldata q) internal pure returns (bytes32) {
        return keccak256(
            abi.encode(
                CART_QUOTE_TYPEHASH,
                q.buyer,
                q.totalUsdPrice,
                q.tokenPriceUsd,
                q.tokenAmount,
                q.deadline,
                q.quoteId
            )
        );
    }

    function _calculateCartTotalUsd(
        CartItem[] calldata items
    ) internal view returns (uint256 totalUsdPrice) {
        uint256 len = items.length;

        for (uint256 i = 0; i < len; ) {
            CartItem calldata item = items[i];
            require(item.quantity > 0, "quantity=0");

            Product memory p = products[item.productId];
            require(p.active, "product inactive");
            require(bytes(p.name).length > 0, "product missing");

            totalUsdPrice += p.usdPrice * item.quantity;

            unchecked {
                ++i;
            }
        }
    }

    function _calculateTokenAmount(
        uint256 usdPrice,
        uint256 tokenPriceUsd
    ) internal view returns (uint256) {
        uint256 tokenUnit = 10 ** uint256(paymentTokenDecimals);
        return (usdPrice * tokenUnit) / tokenPriceUsd;
    }
}