/<config name="thermalLevelMemoryReleaseConfig"/ { profile = "thermal" }
/<config name="HIGH_FREE"/ { profile = "high_free" }
/<config name="MORE_BACKGROUND"/ { profile = "more_background" }
/<\/config>/ { profile = "" }

profile == "thermal" && /^[[:space:]]*<item name="thermal_level_42000"/ {
    thermal_warm += sub(/[|]16-[0-9]+[|]/, "|16-42|")
}
profile == "thermal" && /^[[:space:]]*<item name="thermal_level_51000"/ {
    thermal_hot += sub(/[|]16-[0-9]+[|]/, "|16-50|")
}
profile == "high_free" && /^[[:space:]]*<item name="ExpectedBgCountMap"/ {
    high_free += sub(/[|]16-[0-9]+[|]/, "|16-64|")
}
profile == "more_background" && /^[[:space:]]*<item name="ExpectedBgCountMap"/ {
    more_background += sub(/[|]16-[0-9]+[|]/, "|16-64|")
}

{ print }

END {
    if (thermal_warm != 1 || thermal_hot != 1 || high_free != 1 || more_background != 1)
        exit 1
}
