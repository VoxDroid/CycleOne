# Coverage

```bash
make coverage
```

It runs the unit and UI schemes with coverage on, merges the two results and prints the total for `CycleOne.app`. Below each file that isn't fully covered it lists the lines no test ran.

To do it by hand:

```bash
xcodebuild test -project CycleOne.xcodeproj -scheme CycleOne-Unit \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -enableCodeCoverage YES -resultBundlePath UnitCoverage.xcresult

xcodebuild test -project CycleOne.xcodeproj -scheme CycleOne-UI \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -enableCodeCoverage YES -resultBundlePath UICoverage.xcresult

xcrun xcresulttool merge UnitCoverage.xcresult UICoverage.xcresult --output-path Coverage.xcresult
xcrun xccov view --report --json Coverage.xcresult > coverage.json
python3 scripts/coverage.py coverage.json Coverage.xcresult --require 100
```

The widget extension isn't part of the number. iOS runs it in its own process, where tests can't reach it. Everything it draws and decides is in `CycleOneShared` and is covered as part of the app. What's left in the extension is the description of the widget and three functions of one line that pass WidgetKit's questions on, about 25 lines in all.
