# SwapApp

**SwapApp** is a Solidity smart contract that enables ERC20 token swaps and liquidity management through Uniswap V2.

The contract acts as an intermediary between users and Uniswap V2, handling token transfers, router approvals, swaps, liquidity provision, and liquidity removal.

The project uses **Foundry** for development and integration testing against real contracts on **Arbitrum One** through mainnet forking.

Liquidity operations focus on the USDT0/DAI pool, while swaps support different ERC20 token paths.

> This project is intended for learning and testing purposes. No public deployment is planned.

## Features

- ERC20 token swaps.
- Traditional liquidity provision using two tokens.
- Single-token liquidity provision (Liquidity Zap).
- Liquidity removal through LP token redemption.
- Automatic refund of unused tokens.
- Safe ERC20 transfers and approvals.
- Slippage and deadline protection.
- Integration testing on an Arbitrum One mainnet fork.

## Architecture

The project interacts with three main Uniswap V2 contracts:

- **Router:** Executes swaps and facilitates liquidity operations.
- **Factory:** Creates and registers liquidity pools. SwapApp uses `getPair()` to retrieve the pool address.
- **Pair:** Holds token reserves, executes swaps, and mints or burns LP tokens. The Pair contract is also the ERC20 contract representing the LP tokens.

SwapApp uses OpenZeppelin's `IERC20` interface and `SafeERC20` library for token interactions.

```mermaid
flowchart TD
    User[User] --> App[SwapApp]

    App --> Router[Uniswap V2 Router]
    App --> Factory[Uniswap V2 Factory]

    Factory -->|getPair| Pair[USDT0 / DAI Pair]
    Router -->|Swap / Add / Remove Liquidity| Pair

    Pair --> USDT[USDT0 Reserves]
    Pair --> DAI[DAI Reserves]
    Pair --> LP[LP Tokens]
```

## Technical documentation

### 1. Constructor

[Check implementation](./src/SwapApp.sol)

```solidity
constructor(address V2Router02Address_, address UniswapFactoryAddress_, address USDT_, address DAI_) {
    V2Router02Address = V2Router02Address_;
    UniswapFactoryAddress = UniswapFactoryAddress_;
    USDT = USDT_;
    DAI = DAI_;
}
```

The constructor stores the addresses of the Uniswap V2 Router, Factory, and the two tokens used for liquidity operations.

### 2. swapTokens

Swaps an exact amount of ERC20 tokens through Uniswap V2 and returns the output amount.

```solidity
function swapTokens(uint256 amountIn_, uint256 amountOutMin_, address[] memory path_, address to_, uint256 deadline_) public returns (uint256);
```

| Parameter       | Description                              |
| --------------- | ---------------------------------------- |
| `amountIn_`     | Exact amount of input tokens.            |
| `amountOutMin_` | Minimum acceptable output amount.        |
| `path_`         | Token addresses defining the swap route. |
| `to_`           | Output token recipient.                  |
| `deadline_`     | Transaction expiration timestamp.        |

The contract validates the path, receives the input tokens, approves the router, and executes `swapExactTokensForTokens()`.

The output tokens are transferred directly to the specified recipient.

```mermaid
sequenceDiagram
    participant User
    participant App as SwapApp
    participant Router
    participant Pair

    Note over User,App: User approves SwapApp
    User->>App: swapTokens()
    Note over App: Receive tokens and approve Router
    App->>Router: swapExactTokensForTokens()
    Router->>Pair: Execute swap
    Pair-->>User: Output tokens (if user is recipient)
    Router-->>App: amountsOut
    App-->>User: Return amountOut
    Note over App: Emit TokensSwapped
```

### 3. addLiquidity

Provides liquidity to the USDT0/DAI pool using both tokens directly, without performing a swap.

```solidity
function addLiquidity(uint256 amountADesired_, uint256 amountBDesired_, uint256 amountAMin_, uint256 amountBMin_, uint256 deadline_) external;
```

| Parameter         | Description                           |
| ----------------- | ------------------------------------- |
| `amountADesired_` | Desired amount of USDT0.              |
| `amountBDesired_` | Desired amount of DAI.                |
| `amountAMin_`     | Minimum acceptable USDT0 amount used. |
| `amountBMin_`     | Minimum acceptable DAI amount used.   |
| `deadline_`       | Transaction expiration timestamp.     |

Execution flow:

1. Receive USDT0 and DAI from the user.
2. Approve both tokens to the router.
3. Execute `addLiquidity()`.
4. Mint LP tokens directly to the user.
5. Reset router allowances and refund unused tokens.

Uniswap determines the actual amounts used according to the pool reserve ratio. SwapApp refunds the difference between the desired and used amounts.

```mermaid
flowchart LR
    USDT[USDT0] --> App[SwapApp]
    DAI[DAI] --> App
    App --> Router[Router]
    Router --> Pair[Liquidity Pool]
    Pair --> LP[LP Tokens]
    LP --> User[User]
    App -->|Refund unused tokens| User
```

### 4. zapIn

Provides liquidity using only USDT0 by automatically swapping part of the input amount for DAI.

```solidity
function zapIn(uint256 amountIn_, uint256 amountOutMin_, address[] memory path_, uint256 amountAMin_, uint256 amountBMin_, uint256 deadline_) external;
```

| Parameter       | Description                              |
| --------------- | ---------------------------------------- |
| `amountIn_`     | Total USDT0 input amount.                |
| `amountOutMin_` | Minimum DAI output from the swap.        |
| `path_`         | Swap route from USDT0 to DAI.            |
| `amountAMin_`   | Minimum USDT0 amount used for liquidity. |
| `amountBMin_`   | Minimum DAI amount used for liquidity.   |
| `deadline_`     | Transaction expiration timestamp.        |

The swap path must start with USDT0 and end with DAI.

The input amount is divided into two portions:

```solidity
uint256 amountToSwap = amountIn_ / 2;
uint256 amountRemaining = amountIn_ - amountToSwap;
```

One portion is exchanged for DAI, while the other is retained for liquidity provision.

Both tokens are then added to the pool. LP tokens are minted directly to the user, remaining allowances are reset, and unused tokens are refunded.

```mermaid
flowchart TD
    User[6 USDT0] --> App[SwapApp]

    App --> A[3 USDT0]
    App --> B[3 USDT0]

    B --> Swap[Swap to DAI]
    Swap --> DAI[Received DAI]

    A --> Pool[USDT0 / DAI Pool]
    DAI --> Pool

    Pool --> LP[LP Tokens]
    LP --> Recipient[User]
```

> The current implementation uses a simple 50% split rather than calculating the optimal swap amount based on pool reserves.

### 5. removeLiquidity

Redeems LP tokens and returns the corresponding underlying USDT0 and DAI.

```solidity
function removeLiquidity(uint256 liquidityAmount_, uint256 amountAMin_, uint256 amountBMin_, address to_, uint256 deadline_) external;
```

| Parameter          | Description                         |
| ------------------ | ----------------------------------- |
| `liquidityAmount_` | Amount of LP tokens to redeem.      |
| `amountAMin_`      | Minimum USDT0 amount received.      |
| `amountBMin_`      | Minimum DAI amount received.        |
| `to_`              | Recipient of the underlying tokens. |
| `deadline_`        | Transaction expiration timestamp.   |

The LP token address is retrieved from the Factory:

```solidity
address lpTokenAddress = IFactory(UniswapFactoryAddress).getPair(USDT, DAI);

require(lpTokenAddress != address(0), "Pair does not exist");
```

Since the Pair is also the LP token contract, SwapApp can interact with it through `IERC20`.

Execution flow:

1. Retrieve the LP token address.
2. Transfer LP tokens from the user to SwapApp.
3. Approve the router to spend the LP tokens.
4. Execute `removeLiquidity()`.
5. The Pair burns the LP tokens and transfers the underlying assets to the recipient.

```mermaid
sequenceDiagram
    participant User
    participant App as SwapApp
    participant Factory
    participant Router
    participant Pair

    User->>Pair: approve(SwapApp, liquidity)
    User->>App: removeLiquidity()
    App->>Factory: getPair(USDT, DAI)
    Factory-->>App: Pair address
    App->>Pair: safeTransferFrom(User, SwapApp)
    App->>Pair: forceApprove(Router, liquidity)
    App->>Router: removeLiquidity()
    Router->>Pair: Transfer and burn LP tokens
    Pair-->>User: USDT0 and DAI (if user is recipient)
    Note over App: Emit RemoveLiquidity
```

## Interfaces

### IV2Router02

[Check implementation](./src/interfaces/IV2Router02.sol)

```solidity
interface IV2Router02 {
    function swapExactTokensForTokens(uint256 amountIn, uint256 amountOutMin, address[] calldata path, address to, uint256 deadline) external returns (uint256[] memory amounts);

    function addLiquidity(address tokenA, address tokenB, uint256 amountADesired, uint256 amountBDesired, uint256 amountAMin, uint256 amountBMin, address to, uint256 deadline) external returns (uint256 amountA, uint256 amountB, uint256 liquidity);

    function removeLiquidity(address tokenA, address tokenB, uint256 liquidity, uint256 amountAMin, uint256 amountBMin, address to, uint256 deadline) external returns (uint256 amountA, uint256 amountB);
}
```

### IFactory

[Check implementation](./src/interfaces/IFactory.sol)

```solidity
interface IFactory {
    function getPair(address tokenA, address tokenB) external view returns (address pair);
}
```

`getPair()` returns the liquidity pool address or `address(0)` if the pool does not exist.

## Events

```solidity
event TokensSwapped(address tokenIn, address tokenOut, uint256 amountIn, uint256 amountOut);

event AddLiquidity(address tokenA, address tokenB, uint256 lpTokenAmounts);

event RemoveLiquidity(address tokenA, address tokenB, uint256 lpTokenAmounts, uint256 amountA, uint256 amountB);
```

| Event             | Description                                                 |
| ----------------- | ----------------------------------------------------------- |
| `TokensSwapped`   | Records input and output tokens and amounts.                |
| `AddLiquidity`    | Records the token pair and LP tokens minted.                |
| `RemoveLiquidity` | Records LP tokens redeemed and underlying amounts received. |

`AddLiquidity` is emitted by both `addLiquidity()` and `zapIn()`.

## Testing

The test suite is implemented using Foundry and is located in [SwapApp.t.sol](./test/SwapApp.t.sol).

### Testing environment

| Parameter      | Value                          |
| -------------- | ------------------------------ |
| Network        | Arbitrum One                   |
| Chain ID       | 42161                          |
| Framework      | Foundry                        |
| Solidity       | 0.8.24                         |
| DEX            | Uniswap V2                     |
| Liquidity pool | USDT0/DAI                      |
| Environment    | Mainnet Fork                   |
| RPC            | `https://arb1.arbitrum.io/rpc` |

### Test cases

| Test                              | Description                                                                   |
| --------------------------------- | ----------------------------------------------------------------------------- |
| `testHasBeenDeployedCorrectly`    | Verifies constructor configuration.                                           |
| `testSwapTokensCorrectly`         | Verifies input and output balances and minimum swap output.                   |
| `testCanAddLiquidityCorrectly`    | Verifies LP token reception, contract balances, and allowances.               |
| `testCanZapInCorrectly`           | Verifies single-token liquidity provision, contract balances, and allowances. |
| `testCanRemoveLiquidityCorrectly` | Verifies LP token redemption and reception of both underlying tokens.         |

### Mainnet fork

The tests use real Arbitrum contracts, liquidity pools, and existing token balances.

The following address is impersonated using Foundry's `vm.startPrank()`:

```solidity
address user = 0x4337Ff05c84B9A80Ea0a78dBE7B8E102F66d4c08;
```

No artificial token balances are assigned through `deal()`.

The traditional liquidity test obtains DAI through a preliminary swap, avoiding dependence on the user's initial DAI balance.

All operations are executed locally. No transactions are submitted to the live Arbitrum network.

### Balance verification

Liquidity provision tests compare the user's LP balance before and after the operation.

```solidity
assertGt(lpBalanceAfter, lpBalanceBefore, "LP tokens not received");
```

SwapApp's initial and final token balances are also compared:

```solidity
assertEq(appUsdtBalanceAfter, appUsdtBalanceBefore, "USDT remaining in SwapApp");
assertEq(appDaiBalanceAfter, appDaiBalanceBefore, "DAI remaining in SwapApp");
```

This avoids assuming that newly deployed contract addresses have zero ERC20 balances in the forked state and verifies that the operation does not leave additional tokens in SwapApp.

The tests also verify that remaining router allowances are reset to zero.

### Run all tests

```bash
forge test -vvvv --fork-url https://arb1.arbitrum.io/rpc
```

### Run individual tests

```bash
forge test -vvvv --fork-url https://arb1.arbitrum.io/rpc --match-test testSwapTokensCorrectly

forge test -vvvv --fork-url https://arb1.arbitrum.io/rpc --match-test testCanAddLiquidityCorrectly

forge test -vvvv --fork-url https://arb1.arbitrum.io/rpc --match-test testCanZapInCorrectly

forge test -vvvv --fork-url https://arb1.arbitrum.io/rpc --match-test testCanRemoveLiquidityCorrectly
```

All tests require a fork because `setUp()` interacts with the Uniswap V2 Factory.

### Reproducible testing

A specific block can be selected to reproduce the same network state:

```bash
forge test -vvvv --fork-url https://arb1.arbitrum.io/rpc --fork-block-number <BLOCK_NUMBER>
```

The selected block must contain sufficient user balances and pool liquidity. Historical state availability depends on the RPC provider.

### Test coverage

```bash
forge coverage --fork-url https://arb1.arbitrum.io/rpc
```

Coverage results are pending recalculation for the current implementation.

## Contract addresses

The following contracts are used on Arbitrum One.

| Contract            | Address                                      | Explorer                                                                           |
| ------------------- | -------------------------------------------- | ---------------------------------------------------------------------------------- |
| Uniswap V2 Router02 | `0x4752ba5DBc23f44D87826276BF6Fd6b1C372aD24` | [Arbiscan](https://arbiscan.io/address/0x4752ba5DBc23f44D87826276BF6Fd6b1C372aD24) |
| Uniswap V2 Factory  | `0xf1D7CC64Fb4452F05c498126312eBE29f30Fbcf9` | [Arbiscan](https://arbiscan.io/address/0xf1D7CC64Fb4452F05c498126312eBE29f30Fbcf9) |
| USDT0               | `0xFd086bC7CD5C481DCC9C85ebE478A1C0b69FCbb9` | [Arbiscan](https://arbiscan.io/token/0xFd086bC7CD5C481DCC9C85ebE478A1C0b69FCbb9)   |
| DAI                 | `0xDA10009cBd5D07dd0CeCc66161FC93D7c9000da1` | [Arbiscan](https://arbiscan.io/token/0xDA10009cBd5D07dd0CeCc66161FC93D7c9000da1)   |

The USDT0/DAI Pair address is retrieved dynamically through the Factory.

The token referred to as `USDT` in the Solidity code corresponds to USDT0 on Arbitrum One.

| Token    | Decimals |
| -------- | -------: |
| USDT0    |        6 |
| DAI      |       18 |
| LP token |       18 |

## Project structure

```text
SwapApp/
├── src/
│   ├── SwapApp.sol
│   └── interfaces/
│       ├── IV2Router02.sol
│       └── IFactory.sol
├── test/
│   └── SwapApp.t.sol
├── lib/
│   ├── forge-std/
│   └── openzeppelin-contracts/
├── foundry.toml
└── README.md
```

## Requirements

- [Foundry](https://getfoundry.sh/)
- Solidity 0.8.24
- [OpenZeppelin Contracts](https://docs.openzeppelin.com/contracts/)
- [Forge Standard Library](https://github.com/foundry-rs/forge-std)
- Arbitrum One RPC endpoint

The OpenZeppelin version must be compatible with Solidity 0.8.24 and support `SafeERC20.forceApprove()`.

## Installation

Install Foundry by following the [official installation guide](https://getfoundry.sh/introduction/installation/).

If dependencies are included as Git submodules:

```bash
git submodule update --init --recursive
```

Otherwise, install compatible versions of the required dependencies:

```bash
forge install foundry-rs/forge-std
forge install OpenZeppelin/openzeppelin-contracts
```

Ensure dependency versions are compatible with Solidity 0.8.24.

### Build

```bash
forge build
```

### Test

```bash
forge test -vvvv --fork-url https://arb1.arbitrum.io/rpc
```

## Security considerations

- **Safe ERC20 interactions:** The contract uses `safeTransferFrom()`, `safeTransfer()`, and `forceApprove()` from OpenZeppelin.
- **Slippage protection:** Minimum output and liquidity amounts are configurable by the user. Liquidity minimums are set to zero in tests for simplicity.
- **Deadline protection:** The router rejects expired transactions.
- **Input validation:** Swap path length, zap input and output tokens, and Pair existence are validated.
- **Token refunds:** Unused tokens are returned to the caller after liquidity provision.
- **Allowances:** Remaining router allowances are reset after adding liquidity.
- **LP ownership:** LP tokens are minted directly to the user. Users must approve SwapApp before removing liquidity.
- **External dependencies:** The configured Router and Factory must belong to the same Uniswap V2 deployment.

### Limitations

- Liquidity operations are limited to USDT0/DAI.
- The Liquidity Zap uses a fixed 50% split.
- No dedicated reentrancy protection is implemented.
- No recovery mechanism exists for accidentally transferred tokens.
- Fee-on-transfer and rebasing tokens are not explicitly supported.
- The test suite focuses on successful execution paths and does not exhaustively cover failure scenarios.

The contract has no administrative functions or upgrade mechanism.

Providing liquidity involves risks such as impermanent loss, token price volatility, and smart contract vulnerabilities.

> This project has not been audited and is not intended for production use.

## References

- [Uniswap V2 Deployments](https://developers.uniswap.org/docs/protocols/v2/deployments)
- [Uniswap V2 Router02](https://docs.uniswap.org/contracts/v2/reference/smart-contracts/router-02)
- [Uniswap V2 Factory](https://docs.uniswap.org/contracts/v2/reference/smart-contracts/factory)
- [Uniswap V2 Pair](https://docs.uniswap.org/contracts/v2/reference/smart-contracts/pair)
- [Uniswap V2 Core](https://github.com/Uniswap/v2-core)
- [Uniswap V2 Periphery](https://github.com/Uniswap/v2-periphery)
- [Foundry Documentation](https://getfoundry.sh/)
- [Foundry Fork Testing](https://getfoundry.sh/forge/tests/fork-testing/)
- [OpenZeppelin Contracts](https://docs.openzeppelin.com/contracts/)
- [Arbitrum Documentation](https://docs.arbitrum.io/)

## License

The Solidity source files use the [MIT License](https://opensource.org/licenses/MIT), as specified in their SPDX identifiers.
