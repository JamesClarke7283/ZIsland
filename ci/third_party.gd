# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
extends SceneTree
## Writes the notices of everything in the game that was made by others; they go into every download:
##   godot --headless --path . --script res://ci/third_party.gd -- <file>
## Godot lists the licences of its own parts, so they always fit the version that builds the game. What its official builds
## contain besides is in ci/third_party: look through that again when Godot's version changes.

const FONTS := {
	"Luckiest Guy, Copyright (c) 2010 by Brian J. Bonislawsky DBA Astigmatic (AOETI), Apache License 2.0": "LuckiestGuy-LICENSE.txt",
	"Bangers, SIL Open Font License 1.1": "Bangers-OFL.txt",
	"Lilita One, SIL Open Font License 1.1": "LilitaOne-OFL.txt",
}

var _out: FileAccess
var _missing := false


func _initialize() -> void:
	var to := OS.get_cmdline_user_args()
	_out = FileAccess.open(to[0], FileAccess.WRITE) if to.size() == 1 else null
	if _out == null:
		printerr("Usage: godot --headless --path . --script res://ci/third_party.gd -- <file>")
		quit(1)
		return
	_out.store_line("ZIsland is free software under the GNU General Public License, version 3 or later, see LICENSE.txt.")
	_out.store_line("Its source code: https://git.novora.ai/james/ZIsland")
	_out.store_line("The source code of the Godot Engine in it: https://github.com/godotengine/godot/tree/" + Engine.get_version_info().hash)
	_out.store_line("\nThis software is based in part of the work of the FreeType Team (https://freetype.org).")
	_out.store_line("This software is based in part on the work of the Independent JPEG Group.")
	_out.store_line("\nIt comes with the following work of others.")
	_title("Music, zombie voices and reload sounds: public domain (CC0 1.0), from OpenGameArt.org")
	for l in _read("res://art_source/audio/CREDITS.md").split("\n"):
		var c := l.split("|")
		if c.size() > 5 and c[4].contains("http"):
			_out.store_line("\"%s\" by %s\n    %s" % [c[2].strip_edges(), c[3].strip_edges(), c[4].strip_edges()])
	for font: String in FONTS:
		_title("Font: " + font)
		_out.store_line(_read("res://assets/fonts/" + FONTS[font]).strip_edges())
	_title("Godot Engine %s, https://godotengine.org" % Engine.get_version_info().string)
	_out.store_line(Engine.get_license_text().strip_edges())
	_title("What Godot Engine is made of")
	for part: Dictionary in Engine.get_copyright_info():
		_out.store_line(part.name)
		for p: Dictionary in part.parts:
			for who: String in p.copyright:
				_out.store_line("    Copyright (c) " + who)
			_out.store_line("    Licence: %s\n" % p.license)
	_title("What else is in the official builds of Godot Engine")
	_out.store_line(_read("res://ci/third_party/godot-unlisted.txt").strip_edges())
	var texts := Engine.get_license_info()
	for l: String in texts:
		_title("Licence: " + l)
		_out.store_line(String(texts[l]).strip_edges().replace("\u00c2\u00a9", "\u00a9"))      # Godot reads these texts as Latin-1
	_title("MinGW-w64 runtime")
	_out.store_line(_read("res://ci/third_party/mingw-w64-runtime.txt").strip_edges())
	_out.close()
	quit(1 if _missing else 0)


func _title(t: String) -> void:
	_out.store_line("\n\n%s\n%s\n%s\n" % ["=".repeat(100), t, "=".repeat(100)])


func _read(path: String) -> String:
	var t := FileAccess.get_file_as_string(path)
	if t.is_empty():
		printerr("Missing: " + path)
		_missing = true
	return t
