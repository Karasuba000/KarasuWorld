extends SceneTree
func _initialize(): call_deferred("_run")
func _run():
 var game = root.get_node("Game")
 game.refresh_songs()
 print("PACK=", game.PACK_CHAPTER, " TOTAL=", game.songs.size())
 for s in game.songs:
  print("SONG ", s.get("id"), " | ", s.get("title"), " | source=", s.get("source"), " | pack=", s.get("pack"), " | boss=", game.is_boss(s))
 print("CHAPTER=", game.songs_of_pack(game.PACK_CHAPTER).size())
 quit()
