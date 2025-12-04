# Cross-chain Rebase Token

1. A protocol that allows users to deposit into a vault and return receive rebase tokens that represent the underlying balance in the vault.
2. Rebase token -> balanceOf function is dynamic to show the increasing balance over time.
   1. balance increases linearly over time.
   2. mint tokens to our users every time they perform an action. (minting, burning, transferring, bridging)
3. Interest rate
   1. Individually set the interest rate for each user based on the global interest rate of the protocol at the time the user deposits into the vault.
   2. This global interest rate can only decrease to incentivize/reward early adopters.
   3. Increase token adoption.