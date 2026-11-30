# StickZ

A 2D turn-based stickman fighting game made in Godot 4
## How to play
Each turn, you and the AI secretly pick a move, and both resolve at the same time.
- **Light attack** (8 dmg, 1 stamina): fast, stops a Heavy
- **Heavy attack** (20 dmg, 3 stamina): breaks through Block
- **Block** (1 stamina): stops a Light and refunds the stamina
- **Rest**: recovers 3 stamina, but you take full damage if hit

Light attack beats Heavy attack, Heavy attack beats Block, Block beats Light attack. Bring the AI opponent to 0 health to win.

## Features
- Turn system with a state machine that prevents double inputs
- AI that reacts to its health and stamina, reads the player's habits, and predicts one move ahead
- Pose swaps, lunges, hit flashes, floating damage numbers, and screen shake
- Title, instructions, and game over screens

## Running the project
Open the project folder in Godot 4.x and press F5.

## Credits
- Font: Gochi Hand by Huerta Tipográfica (Google Fonts, SIL Open Font License)
- Stickman sprites: generated with Claude (Anthropic)
