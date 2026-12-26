# Exclusive media playback

## Decision

The plugin root watches `Mpris.players` and pauses other playing players when a new player transitions to playing. The behavior is controlled by the `pauseOtherPlayers` pref (default `true`) with a toggle in Customize → Behavior.

## Consequences

- No extra process: the plugin root is already loaded by the bar widget, so the rule applies even while the panel is closed.
- The watcher arms 1.5 s after startup so players already running when the shell starts are not paused.
- Proxy players (`playerctld`) are ignored to avoid pausing the winner through a proxy.
- The most recently started player wins if two start in the same snapshot.
