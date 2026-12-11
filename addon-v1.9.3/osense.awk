BEGIN {
    values["res_release/trimSwitch"] = "false"
    values["res_release/thermal"] = "46"
    values["res_release/trimNum"] = "0"
    values["res_release/resSwitch"] = "false"
    values["gameSceneConfig/switch"] = "false"
    values["gameSceneConfig/thermal"] = "46"
    values["swap/switch"] = "false"
    values["swap/thermal"] = "46"
    values["swap/maxShrinBytes"] = "819200"
    values["swap/maxSwapOutBytes"] = "409600"
    values["cameraConfig/releaseAvailMemThreshold"] = "2|500-3|500-4|750-6|1000-8|1500-12|2000-16|2500-24|3000"
    values["cameraConfig/releaseMinBgCount"] = "2|2-3|3-4|4-6|6-8|8-12|12-16|18-24|25"
    values["dynaZramConfig/switch"] = "false"
    values["cMemConfig/switch"] = "false"
}

/^[[:space:]]*<config name="/ {
    split($0, fields, "\"")
    section = fields[2]
}
/^[[:space:]]*<\/config>/ { section = "" }

/^[[:space:]]*<item name="/ {
    split($0, fields, "\"")
    key = section "/" fields[2]
    if (key in values)
        seen[key] += sub(/value="[^"]*"/, "value=\"" values[key] "\"")
    if (key == "gameSceneConfig/appMinBgCount")
        app_min += sub(/-16[|][0-9]+-24[|]/, "-16|96-24|")
}

{ print }

END {
    for (key in values)
        if (seen[key] != 1)
            exit 1
    if (app_min != 1)
        exit 1
}
