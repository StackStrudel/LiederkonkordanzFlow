#!/bin/bash
# Save Checkpoint - Run this BEFORE you run out of tokens!

CHECKPOINT_NAME="${1:-auto-checkpoint-$(date +%Y%m%d-%H%M%S)}"

echo "💾 Saving checkpoint: $CHECKPOINT_NAME"

# Save session state
npx @claude-flow/cli@latest session save --name "$CHECKPOINT_NAME" 2>/dev/null

# Export current task context
if [ -n "$CURRENT_TASK" ]; then
  npx @claude-flow/cli@latest memory store --key "current-task-$CHECKPOINT_NAME" --value "$CURRENT_TASK" --namespace tasks
fi

echo "✅ Checkpoint saved! You can resume with:"
echo "   bash .claude-flow/scripts/resume.sh"
