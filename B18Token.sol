// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import { ERC20 } from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import { Ownable } from "@openzeppelin/contracts/access/Ownable.sol";

import { IUniswapV2Factory } from "./interfaces/Uniswap/IUniswapV2Factory.sol";
import { IUniswapV2Pair } from "./interfaces/Uniswap/IUniswapV2Pair.sol";


contract B18Token is ERC20, Ownable
{
    error CreateSwapPairFailed();
    error ZeroAddress();
    error TradeStarted();
    error ParameterError();
    error TradeNotStart();
    error RateError(uint256 maxRate);
    error LackingLiquidity();

    mapping(address => bool) public swapPairList;
    address public feeTo;
    bool public isTraded;

    address public immutable mainPair;
    mapping(address => bool) public tradeWhiteList;
    uint256 public buyFeeRate;
    uint256 public sellFeeRate;
    uint256 public constant RATE_UNIT = 10000;
    uint256 public constant MAX_RATE = 9900;  // 99%;
    address public constant USDC = 0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913;
    address public constant UNISWAP_FACTORY = 0x8909Dc15e40173Ff4699343b6eB8132c65e18eC6;

    constructor(address initialOwner, address feeAddress, uint256 buyRate, uint256 sellRate, address treasuryAddress, address lpAddress) ERC20("B18 Protocol", "B18") Ownable(initialOwner)
    {
        IUniswapV2Factory swapFactory = IUniswapV2Factory(UNISWAP_FACTORY);
        mainPair = swapFactory.createPair(address(this), USDC); // B18-USDC

        if(mainPair == address(0))
            revert CreateSwapPairFailed();
        
        swapPairList[mainPair] = true;
       _setFeeRate(buyRate, sellRate);
       _setFeeTo(feeAddress);

        _mint(treasuryAddress, 1000_0000e18);
        _mint(lpAddress, 10_0000e18);
    }

    function transfer(address to, uint256 value) public override returns (bool) 
    {
        address owner = _msgSender();
        return doTransfer(owner, to, value);
    }

    function transferFrom(address from, address to, uint256 value) public override returns (bool) 
    {
        address spender = _msgSender();
        _spendAllowance(from, spender, value);
        return doTransfer(from, to, value);
    }

     function doTransfer(address sender, address recipient, uint256 amount) private returns (bool)
     {
        uint256 takeFeeRate = 0;
        bool isTaxFree = tradeWhiteList[sender] == true || tradeWhiteList[recipient] == true;

        if (isTaxFree == false && (swapPairList[sender]  == true || swapPairList[recipient] == true)) 
        {
            if (isTraded == false) 
                revert TradeNotStart();

            if(swapPairList[sender] == true)
                takeFeeRate = buyFeeRate;
            else 
                takeFeeRate = sellFeeRate;
        }
        
        uint256 amountReceived = amount;
        if (takeFeeRate > 0) 
        {
            uint256 fee = (amount * takeFeeRate) / RATE_UNIT;

            if (fee > 0)
            {
                _transfer(sender, feeTo, fee);
                amountReceived = amount - fee;
            }
        }
        _transfer(sender, recipient, amountReceived);
        return true;
     }
    function _setFeeRate(uint256 buyRate, uint256 sellRate) private
    {
        if(buyRate > MAX_RATE || sellRate > MAX_RATE)
            revert RateError(MAX_RATE);
        
        buyFeeRate = buyRate;
        sellFeeRate = sellRate;
    }
    function _setFeeTo(address feeAddress) private
    {
        if(feeAddress == address(0))
           revert ZeroAddress();
        
        feeTo = feeAddress;
        tradeWhiteList[feeTo] = true;
    }

    function convert2USDC(uint256 amount) public view returns (uint256)
    {
        return convert2Token(amount, true);
    }

    function convert2B18(uint256 amount) public view returns (uint256)
    {
        return convert2Token(amount, false);
    }

    function convert2Token(uint256 amount, bool is2Usdc) private view returns (uint256) 
    {
        (uint112 reserve0, uint112 reserve1, ) = IUniswapV2Pair(mainPair).getReserves();
        if(reserve0 == 0 || reserve1 == 0) revert LackingLiquidity();

        bool isToken0USDC = IUniswapV2Pair(mainPair).token0() == USDC;
        uint256 reserveUSDC = isToken0USDC ? uint256(reserve0) : uint256(reserve1);
        uint256 reserveB18 = isToken0USDC ? uint256(reserve1) : uint256(reserve0);

        if (is2Usdc) 
        {
            // B18 -> USDC: amount * reserveUSDC / reserveB18
            return (amount * reserveUSDC) / reserveB18;
        } 
        else 
        {
            // USDC -> B18: amount * reserveB18 / reserveUSDC
            return (amount * reserveB18) / reserveUSDC;
        }
    }

    // ADMIN FUNCTIONS
    function setFeeTo(address feeAddress) external onlyOwner
    {
        _setFeeTo(feeAddress);
    }
    function setTradeStart() external onlyOwner
    {
        if(isTraded == true)
            revert TradeStarted();
        
        isTraded = true;
    }
    function setTradeWhiteList(address[] memory accounts, bool[] memory status) external onlyOwner
    {
        if(accounts.length == 0 || accounts.length != status.length)
            revert ParameterError();

        for(uint256 i = 0; i < accounts.length; i++)
        {
            if(accounts[i] != address(0) && tradeWhiteList[accounts[i]] != status[i])
                tradeWhiteList[accounts[i]] = status[i];
        }
    }
    function setSwapPairList(address pair, bool isPair) external onlyOwner
    {
        if(pair == address(0))
           revert ZeroAddress();
        
        if(swapPairList[pair] == isPair)
            revert ParameterError();
        
        swapPairList[pair] = isPair;
    }
    function setFeeRate(uint256 buyRate, uint256 sellRate) external onlyOwner
    {
        _setFeeRate(buyRate, sellRate);
    }
}