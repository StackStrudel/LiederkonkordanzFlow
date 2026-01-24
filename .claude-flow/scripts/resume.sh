#!/bin/bash
# Quick Resume Script - Run this when starting a new session after token exhaustion

echo "🔄 Resuming claude-flow session..."

# Restore last session
echo "📂 Restoring last session..."
npx @claude-flow/cli@latest session restore --latest 2>/dev/null || echo "No previous session found"

# Show recent tasks
echo ""
echo "📋 Recent tasks from memory:"
npx @claude-flow/cli@latest memory search --query "current task" --namespace tasks --limit 3 2>/dev/null || echo "No tasks found"

# Show learned patterns
echo ""
echo "🧠 Loaded optimization patterns:"
npx @claude-flow/cli@latest memory list --namespace patterns --limit 5 2>/dev/null

echo ""
echo "✅ Ready to continue! Your context has been restored."
echo ""
echo "Quick commands:"
echo "  • Save progress: npx @claude-flow/cli@latest session save --name checkpoint"
echo "  • Store learning: npx @claude-flow/cli@latest memory store --key 'name' --value 'data' --namespace patterns"
echo "  • Get routing:    npx @claude-flow/cli@latest hooks pre-task --description 'your task'"
