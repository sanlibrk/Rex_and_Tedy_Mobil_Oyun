"""Reuse the exact original game wave functions and cue table at compile time."""
from pathlib import Path
import re
root=Path(__file__).resolve().parents[2]
source=(root/"Apple/App/GameAudio.swift").read_text()
table=source.split("let tones: [(Double, Double)] = {",1)[1].split("}()",1)[0]
table=re.sub(r"switch cue \{","switch cue {",table)
table=re.sub(r"case \.(\w+):",r'case "\1":',table)
table=table.replace('case "startup": return []','case "startup": return []\n                default:return []')
functions=source[source.index("    private nonisolated static func cueWave"):source.rindex("\n}")]
functions=functions.replace("private nonisolated static func","static func")
content='''import Foundation
import RexGameCore
public enum OriginalAudio {
    static func tones(_ cue:String)->[(Double,Double)] {'''+table+'''
    }
'''+functions+'''
    public static func export(to path:String) throws {
        let root=URL(fileURLWithPath:path)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        let cues=["jump","pickup","charge","completed","finished","land","stomp","damage","death","respawn","shieldHit","upgrade","recharge","swap","combo","glide","roll"]
        for cue in cues {try cueWave(tones(cue)).write(to:root.appendingPathComponent(cue+".wav"))}
        try BrandAudio.startupWave().write(to:root.appendingPathComponent("startup.wav"))
        try BrandAudio.menuWave().write(to:root.appendingPathComponent("menu.wav"))
        try BrandAudio.fireWave().write(to:root.appendingPathComponent("fire.wav"))
        try musicWave().write(to:root.appendingPathComponent("gameplay.wav"))
    }
}
'''
(root/"Android/.native-build/Sources/RexBridge/OriginalAudio.swift").write_text(content)
