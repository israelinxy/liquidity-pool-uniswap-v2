// SPDX-License-Identifier: MIT

pragma solidity 0.8.24;

import "forge-std/Test.sol";
import "../src/SwapApp.sol";

contract SwappAppTest is Test {
    using SafeERC20 for IERC20;

    SwapApp app;

    address uniswapV2SwappRouterAddress = 0x4752ba5DBc23f44D87826276BF6Fd6b1C372aD24;
    address uniswapV2FactoryAddress = 0xf1D7CC64Fb4452F05c498126312eBE29f30Fbcf9;
    address user = 0x4337Ff05c84B9A80Ea0a78dBE7B8E102F66d4c08;
    address USDT = 0xFd086bC7CD5C481DCC9C85ebE478A1C0b69FCbb9;
    address DAI = 0xDA10009cBd5D07dd0CeCc66161FC93D7c9000da1;

    address lpTokenAddress;

    function setUp() public {
        app = new SwapApp(uniswapV2SwappRouterAddress, uniswapV2FactoryAddress, USDT, DAI);

        lpTokenAddress = IFactory(uniswapV2FactoryAddress).getPair(USDT, DAI);

        require(lpTokenAddress != address(0), "Pair does not exist");
    }

    // 1. Deployment test
    function testHasBeenDeployedCorrectly() public view {
        assertEq(app.V2Router02Address(), uniswapV2SwappRouterAddress);
        assertEq(app.UniswapFactoryAddress(), uniswapV2FactoryAddress);
        assertEq(app.USDT(), USDT);
        assertEq(app.DAI(), DAI);
    }

    // 2. Swap tokens test
    function testSwapTokensCorrectly() public {
        vm.startPrank(user);

        uint256 amountIn = 5 * 1e6;
        uint256 amountOutMin = 4 * 1e18;
        uint256 deadline = block.timestamp + 300;

        address[] memory path = new address[](2);
        path[0] = USDT;
        path[1] = DAI;

        IERC20(USDT).forceApprove(address(app), amountIn);

        // Balances before swap
        uint256 usdtBalanceBefore = IERC20(USDT).balanceOf(user);
        uint256 daiBalanceBefore = IERC20(DAI).balanceOf(user);

        // Swap tokens
        uint256 amountOut = app.swapTokens(amountIn, amountOutMin, path, user, deadline);

        // Balances after swap
        uint256 usdtBalanceAfter = IERC20(USDT).balanceOf(user);
        uint256 daiBalanceAfter = IERC20(DAI).balanceOf(user);

        // Check balances
        assertEq(usdtBalanceAfter, usdtBalanceBefore - amountIn);
        assertEq(daiBalanceAfter, daiBalanceBefore + amountOut);
        assertGe(amountOut, amountOutMin);

        vm.stopPrank();
    }

    // 3. Traditional add liquidity test
    function testCanAddLiquidityCorrectly() public {
        vm.startPrank(user);

        uint256 deadline = block.timestamp + 300;

        address[] memory path = new address[](2);
        path[0] = USDT;
        path[1] = DAI;

        // Initial SwapApp balances
        uint256 appUsdtBalanceBefore = IERC20(USDT).balanceOf(address(app));
        uint256 appDaiBalanceBefore = IERC20(DAI).balanceOf(address(app));

        console.log("Initial USDT balance:", appUsdtBalanceBefore);
        console.log("Initial DAI balance:", appDaiBalanceBefore);

        // Obtain DAI through a swap
        IERC20(USDT).forceApprove(address(app), 3 * 1e6);
        uint256 daiReceived = app.swapTokens(3 * 1e6, 2 * 1e18, path, user, deadline);

        uint256 amountADesired = 3 * 1e6;
        uint256 amountBDesired = daiReceived;

        // LP balance before adding liquidity
        uint256 lpBalanceBefore = IERC20(lpTokenAddress).balanceOf(user);

        // Approve both tokens
        IERC20(USDT).forceApprove(address(app), amountADesired);
        IERC20(DAI).forceApprove(address(app), amountBDesired);

        // Add liquidity
        app.addLiquidity(amountADesired, amountBDesired, 0, 0, deadline);

        // LP balance after adding liquidity
        uint256 lpBalanceAfter = IERC20(lpTokenAddress).balanceOf(user);

        assertGt(lpBalanceAfter, lpBalanceBefore, "LP tokens not received");

        // Final SwapApp balances
        uint256 appUsdtBalanceAfter = IERC20(USDT).balanceOf(address(app));
        uint256 appDaiBalanceAfter = IERC20(DAI).balanceOf(address(app));

        console.log("Final USDT balance:", appUsdtBalanceAfter);
        console.log("Final DAI balance:", appDaiBalanceAfter);
        console.log("LP tokens received:", lpBalanceAfter - lpBalanceBefore);

        // Check no additional tokens remain in SwapApp
        assertEq(appUsdtBalanceAfter, appUsdtBalanceBefore, "USDT remaining in SwapApp");
        assertEq(appDaiBalanceAfter, appDaiBalanceBefore, "DAI remaining in SwapApp");

        // Check allowances
        assertEq(IERC20(USDT).allowance(address(app), uniswapV2SwappRouterAddress), 0, "USDT allowance not reset");
        assertEq(IERC20(DAI).allowance(address(app), uniswapV2SwappRouterAddress), 0, "DAI allowance not reset");

        vm.stopPrank();
    }

    // 4. Liquidity Zap test
    function testCanZapInCorrectly() public {
        vm.startPrank(user);

        uint256 amountIn = 6 * 1e6;
        uint256 amountOutMin = 2 * 1e18;
        uint256 deadline = block.timestamp + 300;

        address[] memory path = new address[](2);
        path[0] = USDT;
        path[1] = DAI;

        // Initial SwapApp balances
        uint256 appUsdtBalanceBefore = IERC20(USDT).balanceOf(address(app));
        uint256 appDaiBalanceBefore = IERC20(DAI).balanceOf(address(app));

        console.log("Initial USDT balance:", appUsdtBalanceBefore);
        console.log("Initial DAI balance:", appDaiBalanceBefore);

        // LP balance before zap
        uint256 lpBalanceBefore = IERC20(lpTokenAddress).balanceOf(user);

        IERC20(USDT).forceApprove(address(app), amountIn);

        // Liquidity Zap
        app.zapIn(amountIn, amountOutMin, path, 0, 0, deadline);

        // LP balance after zap
        uint256 lpBalanceAfter = IERC20(lpTokenAddress).balanceOf(user);

        assertGt(lpBalanceAfter, lpBalanceBefore, "LP tokens not received");

        // Final SwapApp balances
        uint256 appUsdtBalanceAfter = IERC20(USDT).balanceOf(address(app));
        uint256 appDaiBalanceAfter = IERC20(DAI).balanceOf(address(app));

        console.log("Final USDT balance:", appUsdtBalanceAfter);
        console.log("Final DAI balance:", appDaiBalanceAfter);
        console.log("LP tokens received:", lpBalanceAfter - lpBalanceBefore);

        // Check no additional tokens remain in SwapApp
        assertEq(appUsdtBalanceAfter, appUsdtBalanceBefore, "USDT remaining in SwapApp");
        assertEq(appDaiBalanceAfter, appDaiBalanceBefore, "DAI remaining in SwapApp");

        // Check allowances
        assertEq(IERC20(USDT).allowance(address(app), uniswapV2SwappRouterAddress), 0, "USDT allowance not reset");
        assertEq(IERC20(DAI).allowance(address(app), uniswapV2SwappRouterAddress), 0, "DAI allowance not reset");

        vm.stopPrank();
    }

    // 5. Remove liquidity test
    function testCanRemoveLiquidityCorrectly() public {
        vm.startPrank(user);

        uint256 deadline = block.timestamp + 300;

        address[] memory path = new address[](2);
        path[0] = USDT;
        path[1] = DAI;

        // LP balance before adding liquidity
        uint256 lpBalanceBeforeAdd = IERC20(lpTokenAddress).balanceOf(user);

        // Add liquidity through zapIn
        IERC20(USDT).forceApprove(address(app), 6 * 1e6);
        app.zapIn(6 * 1e6, 2 * 1e18, path, 0, 0, deadline);

        // Calculate received LP tokens
        uint256 lpBalanceBeforeRemove = IERC20(lpTokenAddress).balanceOf(user);
        uint256 liquidityAmount = lpBalanceBeforeRemove - lpBalanceBeforeAdd;

        assertGt(liquidityAmount, 0);

        // Approve LP tokens
        IERC20(lpTokenAddress).forceApprove(address(app), liquidityAmount);

        // Balances before removing liquidity
        uint256 usdtBalanceBefore = IERC20(USDT).balanceOf(user);
        uint256 daiBalanceBefore = IERC20(DAI).balanceOf(user);

        // Remove liquidity
        app.removeLiquidity(liquidityAmount, 0, 0, user, deadline);

        // Check LP balance
        assertEq(IERC20(lpTokenAddress).balanceOf(user), lpBalanceBeforeAdd);

        // Check received tokens
        assertGt(IERC20(USDT).balanceOf(user), usdtBalanceBefore);
        assertGt(IERC20(DAI).balanceOf(user), daiBalanceBefore);

        // Check no LP tokens remain in SwapApp
        assertEq(IERC20(lpTokenAddress).balanceOf(address(app)), 0);

        vm.stopPrank();
    }
}
