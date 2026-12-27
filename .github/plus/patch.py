import sys
variant = sys.argv[1]
def edit(path, old, new):
    s = open(path).read(); assert s.count(old) == 1, (path, old, s.count(old)); open(path, "w").write(s.replace(old, new))
A = "Find The Imposter/"
P = A + "Views/GameSetup/GameSettingsView.swift"
edit(P, "                if count < range.upperBound {\n", "                TapLog.write(\"ACTION plus \\(count)\")\n                if count < range.upperBound {\n")
edit(P, "                if count > range.lowerBound {\n", "                TapLog.write(\"ACTION minus \\(count)\")\n                if count > range.lowerBound {\n")
edit(P, '            .accessibilityLabel("Increase \\(accessibilityNoun)")\n',
 '            .accessibilityLabel("Increase \\(accessibilityNoun)")\n            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }, action: { TapLog.write("plus frame \\($0)") })\n            .onAppear { TapLog.write("appear"); TapLog.watch() }\n')
if variant == "no-transition":
    edit(A + "ContentView.swift", "reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8)", "nil")
if variant == "no-background":
    edit(A + "Views/Components/AnimatedBackground.swift", "guard !reduceMotion else {", "guard false else {")
if variant == "no-picker":
    edit(A + "Views/PlayerSetup/PlayerSetupView.swift", ".pickerStyle(.segmented)", ".pickerStyle(.menu)")
