// SPDX-License-Identifier: MIT

pragma solidity 0.8.24;

import "./interfaces/IV2Router02.sol";
import "./interfaces/IFactory.sol";
import "../lib/openzeppelin-contracts/contracts/token/ERC20/IERC20.sol";
import "../lib/openzeppelin-contracts/contracts/token/ERC20/utils/SafeERC20.sol";

contract SwapApp {
    using SafeERC20 for IERC20;

    address public V2Router02Address;
    address public UniswapFactoryAddress;
    address public USDT;
    address public DAI;

    event TokensSwapped(address tokenIn, address tokenOut, uint256 amountIn, uint256 amountOut);
    event AddLiquidity(address tokenA, address tokenB, uint256 lpTokenAmounts);
    event RemoveLiquidity(address tokenA, address tokenB, uint256 lpTokenAmounts, uint256 amountA, uint256 amountB);

    constructor(address V2Router02Address_, address UniswapFactoryAddress_, address USDT_, address DAI_) {
        V2Router02Address = V2Router02Address_;
        UniswapFactoryAddress = UniswapFactoryAddress_;
        USDT = USDT_;
        DAI = DAI_;
    }

    // 1. Swap tokens
    function swapTokens(
        uint256 amountIn_,
        uint256 amountOutMin_,
        address[] memory path_,
        address to_,
        uint256 deadline_
    ) public returns (uint256) {
        require(path_.length >= 2, "Invalid path");

        IERC20(path_[0]).safeTransferFrom(msg.sender, address(this), amountIn_);
        IERC20(path_[0]).forceApprove(V2Router02Address, amountIn_);

        uint256[] memory amountsOut =
            IV2Router02(V2Router02Address).swapExactTokensForTokens(amountIn_, amountOutMin_, path_, to_, deadline_);

        emit TokensSwapped(path_[0], path_[path_.length - 1], amountsOut[0], amountsOut[amountsOut.length - 1]);

        return amountsOut[amountsOut.length - 1];
    }

    // 2. Add liquidity with two tokens
    function addLiquidity(
        uint256 amountADesired_,
        uint256 amountBDesired_,
        uint256 amountAMin_,
        uint256 amountBMin_,
        uint256 deadline_
    ) external {
        // Receive both tokens
        IERC20(USDT).safeTransferFrom(msg.sender, address(this), amountADesired_);
        IERC20(DAI).safeTransferFrom(msg.sender, address(this), amountBDesired_);

        // Approve Router
        IERC20(USDT).forceApprove(V2Router02Address, amountADesired_);
        IERC20(DAI).forceApprove(V2Router02Address, amountBDesired_);

        // Add liquidity
        (uint256 amountAUsed, uint256 amountBUsed, uint256 lpTokenAmount) = IV2Router02(V2Router02Address)
            .addLiquidity(USDT, DAI, amountADesired_, amountBDesired_, amountAMin_, amountBMin_, msg.sender, deadline_);

        // Reset allowances
        IERC20(USDT).forceApprove(V2Router02Address, 0);
        IERC20(DAI).forceApprove(V2Router02Address, 0);

        // Refund unused tokens
        if (amountADesired_ > amountAUsed) {
            IERC20(USDT).safeTransfer(msg.sender, amountADesired_ - amountAUsed);
        }

        if (amountBDesired_ > amountBUsed) {
            IERC20(DAI).safeTransfer(msg.sender, amountBDesired_ - amountBUsed);
        }

        emit AddLiquidity(USDT, DAI, lpTokenAmount);
    }

    // 3. Liquidity Zap
    function zapIn(
        uint256 amountIn_,
        uint256 amountOutMin_,
        address[] memory path_,
        uint256 amountAMin_,
        uint256 amountBMin_,
        uint256 deadline_
    ) external {
        // Validate path
        require(path_.length >= 2, "Invalid path");
        require(path_[0] == USDT, "Invalid input token");
        require(path_[path_.length - 1] == DAI, "Invalid output token");

        // Split the amount
        uint256 amountToSwap = amountIn_ / 2;
        uint256 amountRemaining = amountIn_ - amountToSwap;

        // Swap tokens
        IERC20(USDT).safeTransferFrom(msg.sender, address(this), amountRemaining);
        uint256 swappedAmount = swapTokens(amountToSwap, amountOutMin_, path_, address(this), deadline_);

        // Approve Router
        IERC20(USDT).forceApprove(V2Router02Address, amountRemaining);
        IERC20(DAI).forceApprove(V2Router02Address, swappedAmount);

        // Add liquidity
        (uint256 amountAUsed, uint256 amountBUsed, uint256 lpTokenAmount) = IV2Router02(V2Router02Address)
            .addLiquidity(USDT, DAI, amountRemaining, swappedAmount, amountAMin_, amountBMin_, msg.sender, deadline_);

        // Reset allowances
        IERC20(USDT).forceApprove(V2Router02Address, 0);
        IERC20(DAI).forceApprove(V2Router02Address, 0);

        // Refund unused tokens
        if (amountRemaining > amountAUsed) {
            IERC20(USDT).safeTransfer(msg.sender, amountRemaining - amountAUsed);
        }

        if (swappedAmount > amountBUsed) {
            IERC20(DAI).safeTransfer(msg.sender, swappedAmount - amountBUsed);
        }

        emit AddLiquidity(USDT, DAI, lpTokenAmount);
    }

    // 4. Remove liquidity
    function removeLiquidity(
        uint256 liquidityAmount_,
        uint256 amountAMin_,
        uint256 amountBMin_,
        address to_,
        uint256 deadline_
    ) external {
        // Get LP token address
        address lpTokenAddress = IFactory(UniswapFactoryAddress).getPair(USDT, DAI);

        require(lpTokenAddress != address(0), "Pair does not exist");

        // Receive LP tokens
        IERC20(lpTokenAddress).safeTransferFrom(msg.sender, address(this), liquidityAmount_);

        // Approve Router
        IERC20(lpTokenAddress).forceApprove(V2Router02Address, liquidityAmount_);

        // Remove liquidity
        (uint256 amountA, uint256 amountB) = IV2Router02(V2Router02Address)
            .removeLiquidity(USDT, DAI, liquidityAmount_, amountAMin_, amountBMin_, to_, deadline_);

        emit RemoveLiquidity(USDT, DAI, liquidityAmount_, amountA, amountB);
    }
}
