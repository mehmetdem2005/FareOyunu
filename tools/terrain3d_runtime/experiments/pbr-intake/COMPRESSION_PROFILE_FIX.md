# RC1 enum correction
46289146241 failed before compression: Image.COMPRESS_PROFILE_DEFAULT not defined in official 4.8 RC1. Use existing COMPRESS_PROFILE_MAX_QUALITY for ETC2 and ASTC4, COMPRESS_PROFILE_COMPRESSED for ASTC6. Preserve RGBA channel and exact format gates. No measured quality yet.
