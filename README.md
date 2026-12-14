# Foundry MultiSig Wallet

Owner အများအပြားက ETH လွှဲပြောင်းမှုနဲ့ contract call တွေကို အတည်ပြုနိုင်တဲ့ Solidity လေ့ကျင့်ခန်းပါ။ Deploy လုပ်ချိန်မှာ owner စာရင်းနဲ့ လိုအပ်တဲ့ အတည်ပြုချက်အရေအတွက်ကို သတ်မှတ်နိုင်တယ်။

## 2-of-3 ဥပမာ

1. Alice က David ဆီကို 1 ETH ပို့ဖို့ `submitTransaction` နဲ့ အဆိုပြုတယ်။ ဒီအချိန်မှာ အတည်ပြုချက် သုညရှိတယ်။
2. Alice နဲ့ Bob က `confirmTransaction` နဲ့ တစ်ကြိမ်စီ အတည်ပြုတယ်။
3. ငွေမလွှဲရသေးခင် Bob က `revokeConfirmation` နဲ့ သူ့အတည်ပြုချက်ကို ပြန်ရုပ်သိမ်းရင် တစ်ခုသာ ကျန်မယ်။
4. အတည်ပြုချက် ပြန်ပြည့်တဲ့အခါ owner တစ်ယောက်က `executeTransaction` ကို ခေါ်ပြီး လွှဲနိုင်တယ်။

Wallet က ETH ကို မည်သူ့ဆီကမဆို လက်ခံနိုင်တယ်။ Owner မဟုတ်သူက ငွေလွှဲဖို့ အဆိုပြုတာ၊ အတည်ပြုတာနဲ့ လုပ်ဆောင်တာတွေကို contract က တားထားတယ်။

## စတင်အသုံးပြုပုံ

[Foundry](https://getfoundry.sh/) နဲ့ Git လိုတယ်။ Project folder ထဲကနေ အောက်ပါ command တွေကို သုံးပါ။ `remappings.txt` က project နဲ့ အဆင့်တူတဲ့ `../shared-libraries` ထဲက library တွေကို သုံးတယ်။ ရှိပြီးသား library ကို ထပ်ဒေါင်းလုဒ်လုပ်စရာ မလိုပါ။

```sh
git clone --depth 1 --branch v1.18.0 https://github.com/foundry-rs/forge-std.git ../shared-libraries/forge-std
git clone --depth 1 --branch v5.5.0 https://github.com/OpenZeppelin/openzeppelin-contracts.git ../shared-libraries/openzeppelin-contracts
```

## စစ်ဆေးပုံ

```sh
forge fmt --check
forge build --sizes
forge test -vv
forge test --match-test testDepositApproveAndExecuteOnce -vvvv
forge test --match-test testFuzz --fuzz-runs 1000
forge coverage --exclude-tests
```

Test တွေအားလုံး local EVM မှာ ပြေးတယ်။ RPC URL နဲ့ private key မလိုပါ။

| ဖိုင် | အကြောင်းအရာ |
| --- | --- |
| [MultiSigWallet.sol](src/MultiSigWallet.sol) | Owner စာရင်း၊ အတည်ပြုချက်နဲ့ transaction လုပ်ဆောင်ပုံ |
| [DeployMultiSigWallet.s.sol](script/DeployMultiSigWallet.s.sol) | `run(address[] owners, uint256 requiredConfirmations)` နဲ့ Wallet တည်ဆောက်ပုံ |
| [WalletDeployment.t.sol](test/WalletDeployment.t.sol) | Owner စာရင်းနဲ့ လိုအပ်တဲ့ အတည်ပြုချက် အနည်းဆုံး၊ အများဆုံး ကန့်သတ်ချက်များ |
| [MultiSigWalletTest.t.sol](test/MultiSigWalletTest.t.sol) | ETH လွှဲခြင်း၊ ERC-20 token လွှဲခြင်း၊ event များ၊ ခွင့်ပြုချက်များ၊ လွှဲမအောင်မြင်ရင် ပြန်စမ်းခြင်းနဲ့ fuzz tests |

ဒီ project ကို သင်ယူဖို့ ရေးထားပြီး လွတ်လပ်တဲ့ security audit မလုပ်ရသေးပါ။ Wallet ရဲ့ low-level `call` က ပြန်ပေးတဲ့ data ကို မစစ်ပါ။ ERC-20 လွှဲပြောင်းမှု test မှာ OpenZeppelin token ကို သုံးထားတယ်။
