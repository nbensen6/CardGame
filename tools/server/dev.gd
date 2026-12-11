## The room server's stand-in for game/ui/dev.gd. The host reads Dev.hand (a
## forced test hand from the command line); the real file also knows how to
## draw cards, which the server has no code for. Nobody forces a hand online.
class_name Dev
extends RefCounted

static var hand: Array = []
