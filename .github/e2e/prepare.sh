#!/bin/bash
# Copies the app's own rules and connection code next to the bots
set -e
APP="Find The Imposter"; D=.github/e2e/Sources/Game
cp "$APP"/Models/*.swift "$APP"/Models/Nearby/*.swift "$APP"/ViewModels/*.swift "$APP"/ViewModels/Nearby/*.swift \
   "$APP"/Services/Nearby/*.swift "$APP/Services/WordDataService.swift" "$APP/Services/CustomWordService.swift" $D/
sed -i '' "s#guard let url = Bundle.main.url(forResource: \"WordData\", withExtension: \"json\") else {#guard let url = Optional(URL(fileURLWithPath: \"$PWD/$APP/Resources/WordData.json\")) else {#" $D/WordDataService.swift
