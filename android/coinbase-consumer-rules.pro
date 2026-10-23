# Conservative fallback for the missing consumer file in coinbase_wallet_sdk 1.0.10.
# Keep the SDK's reflection/serialization entry points until upstream fixes packaging.
-keep class com.coinbase.** { *; }
