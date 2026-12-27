import Foundation
import Game

setvbuf(stdout, nil, _IOLBF, 0)
if CommandLine.arguments.contains("probe") { runProbe() }
else if CommandLine.arguments.contains("host") { runHostBot() } else { runGuestBots() }
RunLoop.main.run()
