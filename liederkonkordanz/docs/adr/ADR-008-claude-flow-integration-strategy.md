# ADR-008: Claude-Flow Integration Strategy

## Status
**Accepted**

## Date
2026-01-24

## Context

The LiederKonkordanz application can benefit from AI-assisted features during both development and runtime. Claude-Flow provides a comprehensive multi-agent orchestration framework that can enhance the project in several ways:

### Development-Time Use Cases

1. **Parallel Agent Development**: Spawn concurrent agents for faster feature implementation
2. **Code Quality**: Automated code review, security auditing, testing
3. **Documentation**: AI-assisted documentation generation
4. **Pattern Learning**: Store and retrieve successful development patterns

### Runtime Use Cases (Potential)

1. **Semantic Search Enhancement**: AI-powered query expansion and understanding
2. **Content Analysis**: Deep analysis of hymn texts for thematic connections
3. **Export Customization**: AI-assisted report generation and formatting

### Integration Requirements

1. **Non-Blocking**: Development workflow should not depend on AI availability
2. **Offline-Compatible**: Core application must work without AI
3. **Cost-Effective**: Minimize API costs through smart routing
4. **Reproducible**: AI-assisted development should produce consistent results

### Available Claude-Flow Features

From the claude-flow CLI and MCP tools:
- Multi-agent swarm orchestration
- Memory storage and retrieval (HNSW-indexed)
- Hooks system for pre/post task processing
- Neural pattern training
- Session management
- Model routing with 3-tier cost optimization

## Decision

**We will integrate Claude-Flow for development-time assistance only, keeping the runtime application AI-free for full offline capability. Development assistance will use the hierarchical swarm topology with specialized agents.**

### Integration Architecture

```
+----------------------------------------------------------------+
|                    Development Environment                       |
+----------------------------------------------------------------+
|                                                                  |
|   +------------------+     +------------------+                  |
|   | Claude Code      |     | Claude-Flow CLI  |                  |
|   | (Primary IDE)    |<--->| (Coordination)   |                  |
|   +------------------+     +------------------+                  |
|            |                        |                            |
|            v                        v                            |
|   +------------------+     +------------------+                  |
|   | Task Tool        |     | Memory System    |                  |
|   | (Agent Spawning) |     | (Pattern Store)  |                  |
|   +------------------+     +------------------+                  |
|            |                        |                            |
|            +--------+    +----------+                            |
|                     |    |                                       |
|                     v    v                                       |
|            +------------------+                                  |
|            | Swarm Agents     |                                  |
|            | (Concurrent)     |                                  |
|            +------------------+                                  |
|                                                                  |
+----------------------------------------------------------------+
                              |
                              v
+----------------------------------------------------------------+
|                    LiederKonkordanz Codebase                     |
|           (AI-free, fully offline-capable application)           |
+----------------------------------------------------------------+
```

### Development Swarm Configuration

#### Topology Selection

```bash
# Initialize with anti-drift hierarchical topology
npx @claude-flow/cli@latest swarm init \
  --topology hierarchical \
  --max-agents 8 \
  --strategy specialized
```

**Rationale:**
- `hierarchical`: Coordinator prevents agent drift
- `max-agents 8`: Small team for focused work
- `specialized`: Clear role separation

#### Agent Roles for LiederKonkordanz

| Agent Type | Role | Primary Tasks |
|------------|------|---------------|
| `coordinator` | Orchestration | Task distribution, progress tracking |
| `researcher` | Analysis | Codebase analysis, requirement gathering |
| `architect` | Design | Architecture decisions, API design |
| `coder` | Implementation | Feature development, bug fixes |
| `tester` | Quality | Test writing, coverage analysis |
| `reviewer` | Quality Gate | Code review, security checks |
| `docs-writer` | Documentation | API docs, user guides |

#### Standard Development Workflows

**Feature Development Swarm:**

```typescript
// Spawn swarm for new feature
Bash("npx @claude-flow/cli@latest swarm init --topology hierarchical --max-agents 6");

// Parallel agent tasks
Task({
  prompt: "Research existing search implementation patterns in the codebase",
  subagent_type: "researcher",
  run_in_background: true
});

Task({
  prompt: "Design the new hybrid search architecture following ADR-004",
  subagent_type: "architect",
  run_in_background: true
});

Task({
  prompt: "Implement BM25 lexical search following German language requirements",
  subagent_type: "coder",
  run_in_background: true
});

Task({
  prompt: "Write comprehensive tests for search functionality",
  subagent_type: "tester",
  run_in_background: true
});
```

**Bug Fix Swarm:**

```typescript
// Smaller swarm for bug fixes
Bash("npx @claude-flow/cli@latest swarm init --topology hierarchical --max-agents 4");

Task({
  prompt: "Analyze the bug: German umlauts not handled correctly in Bible references",
  subagent_type: "researcher",
  run_in_background: true
});

Task({
  prompt: "Fix the umlaut handling in BibleReferenceParser",
  subagent_type: "coder",
  run_in_background: true
});

Task({
  prompt: "Write regression tests for German character handling",
  subagent_type: "tester",
  run_in_background: true
});
```

### Memory Integration

#### Pattern Storage

Store successful development patterns for reuse:

```bash
# Store a successful pattern
npx @claude-flow/cli@latest memory store \
  --namespace patterns \
  --key "german-text-normalization" \
  --value "Normalize German text: ae->ae, oe->oe, ue->ue, ss->ss before comparison. Use localeCompare('de') for sorting."

# Store solution to common issue
npx @claude-flow/cli@latest memory store \
  --namespace solutions \
  --key "indexeddb-binary-data" \
  --value "Store Float32Array as ArrayBuffer in IndexedDB. Convert back with new Float32Array(buffer)."
```

#### Pattern Retrieval

Before starting work, check for relevant patterns:

```bash
# Search for relevant patterns
npx @claude-flow/cli@latest memory search \
  --query "German text handling normalization" \
  --namespace patterns

# Retrieve specific solution
npx @claude-flow/cli@latest memory retrieve \
  --key "german-text-normalization" \
  --namespace patterns
```

### Hooks Integration

#### Pre-Task Hook

Get routing recommendations before spawning agents:

```bash
# Get task routing recommendation
npx @claude-flow/cli@latest hooks pre-task \
  --description "Implement HNSW vector index for hymn embeddings"
```

**Expected Response:**
```
[TASK_MODEL_RECOMMENDATION] Use model="sonnet"
[AGENT_SUGGESTION] agents: architect, coder, tester
[COMPLEXITY] high
[ESTIMATED_TOKENS] 50000
```

#### Post-Task Hook

Record successful completions for learning:

```bash
# Record successful task completion
npx @claude-flow/cli@latest hooks post-task \
  --task-id "impl-hnsw-index" \
  --success true \
  --store-results true
```

### Model Routing Strategy

Leverage the 3-tier routing system for cost optimization:

| Task Type | Recommended Tier | Model |
|-----------|------------------|-------|
| Simple transforms | Tier 1 | Agent Booster (no LLM) |
| Bug fixes, small features | Tier 2 | Haiku |
| Architecture, security | Tier 3 | Sonnet/Opus |

```typescript
// For simple code transforms, use Edit tool directly
// (Tier 1 - no LLM cost)
Edit({
  file_path: "/workspaces/codespaces-blank/liederkonkordanz/src/lib/utils/text.ts",
  old_string: "let ",
  new_string: "const ",
  replace_all: true
});

// For moderate tasks, specify haiku model
Task({
  prompt: "Fix the typo in error message",
  subagent_type: "coder",
  model: "haiku"  // Tier 2
});

// For complex tasks, use default (sonnet) or specify opus
Task({
  prompt: "Design the security architecture for user data",
  subagent_type: "security-architect",
  model: "opus"  // Tier 3
});
```

### Session Management

Maintain development context across sessions:

```bash
# Start new session
npx @claude-flow/cli@latest hooks session-start \
  --session-id "liederkonkordanz-dev-$(date +%Y%m%d)"

# Restore previous session
npx @claude-flow/cli@latest hooks session-restore \
  --latest

# End session with summary
npx @claude-flow/cli@latest hooks session-end \
  --generate-summary true \
  --export-metrics true
```

### CI/CD Integration (Optional)

For automated development assistance:

```yaml
# .github/workflows/claude-flow-assist.yml
name: Claude-Flow Assist

on:
  pull_request:
    types: [opened, synchronize]

jobs:
  code-review:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Run Claude-Flow Code Review
        run: |
          npx @claude-flow/cli@latest swarm init --topology hierarchical --max-agents 3
          # Note: Actual agent spawning would require Task tool
          # This is for documentation purposes
        env:
          ANTHROPIC_API_KEY: ${{ secrets.ANTHROPIC_API_KEY }}
```

### Boundaries: What Stays AI-Free

The following components remain completely AI-free for offline operation:

1. **Search Engine**: BM25 + HNSW vector search (pre-computed embeddings)
2. **Data Persistence**: IndexedDB operations
3. **Export Generation**: All format generators
4. **UI Components**: All Svelte components
5. **Service Worker**: Caching and offline support
6. **Bible/Hymn Parsing**: XML parsing logic

### Integration Points Summary

```
Development Phase:
├── Feature Planning
│   └── Memory search for similar patterns
├── Implementation
│   └── Multi-agent swarm (researcher, architect, coder, tester)
├── Review
│   └── Reviewer agent for code quality
├── Documentation
│   └── Docs-writer agent
└── Learning
    └── Post-task hooks to store patterns

Runtime Phase:
└── NO AI INTEGRATION (fully offline)
```

## Consequences

### Positive

1. **Accelerated Development**: Parallel agents speed up feature work
2. **Consistent Quality**: Automated review catches issues early
3. **Knowledge Preservation**: Memory system retains successful patterns
4. **Cost Optimization**: 3-tier routing minimizes API costs
5. **Offline-First Maintained**: Runtime app remains fully offline-capable

### Negative

1. **Development Dependency**: Requires API access during development
2. **Learning Curve**: Team must learn Claude-Flow patterns
3. **Coordination Overhead**: Swarm setup adds initial complexity
4. **Cost**: Development assistance incurs API costs

### Mitigations

- Document standard swarm configurations
- Create project-specific agent prompts
- Set budget limits on API usage
- Train team on Claude-Flow patterns

## Alternatives Considered

### Full Runtime AI Integration

**Pros:**
- AI-powered semantic search at runtime
- Dynamic hymn analysis
- Personalized recommendations

**Cons:**
- Breaks offline-first requirement
- Ongoing API costs
- Privacy concerns with hymn data
- Added complexity

**Why Rejected:** Core requirement is offline operation.

### No AI Integration

**Pros:**
- Simpler development workflow
- No API costs
- No learning curve

**Cons:**
- Slower development
- Manual code review only
- No pattern learning

**Why Rejected:** AI assistance provides significant development velocity benefits.

### Different AI Framework (LangChain, AutoGPT)

**Pros:**
- Alternative ecosystems
- Different agent patterns

**Cons:**
- Less integrated with Claude
- Different tooling
- Separate learning curve

**Why Rejected:** Claude-Flow provides native Claude integration with proven patterns.

## Implementation Notes

### Required Environment Variables

```bash
# API Keys
export ANTHROPIC_API_KEY="sk-ant-..."

# Optional: Configure defaults
export CLAUDE_FLOW_LOG_LEVEL="info"
export CLAUDE_FLOW_MEMORY_PATH="./data/memory"
```

### Project-Specific Agent Prompts

Create standardized prompts for this project:

```typescript
// src/dev/agent-prompts.ts
export const AGENT_PROMPTS = {
  researcher: `You are analyzing the LiederKonkordanz codebase.
    This is a German hymn concordance PWA using Svelte 5, IndexedDB,
    and HNSW vector search. Focus on German language handling,
    Bible reference formats, and offline-first patterns.`,

  coder: `You are implementing features for LiederKonkordanz.
    Follow these conventions:
    - Use Svelte 5 runes for reactivity
    - Handle German characters (umlauts, eszett) properly
    - Maintain offline-first capability
    - Reference ADRs in /docs/adr/ for architecture decisions`,

  tester: `You are writing tests for LiederKonkordanz.
    Use Vitest with @testing-library/svelte.
    Test German text handling thoroughly.
    Ensure offline scenarios are covered.`
};
```

### Health Check

Verify Claude-Flow integration:

```bash
# Check system status
npx @claude-flow/cli@latest doctor --fix

# Verify memory system
npx @claude-flow/cli@latest memory init --verbose

# Test swarm initialization
npx @claude-flow/cli@latest swarm status
```

## References

- Claude-Flow Documentation: https://github.com/ruvnet/claude-flow
- ADR-001: Overall Architecture Pattern
- ADR-002: Embedding and Vector Search Strategy
- CLAUDE.md: Claude Code Configuration
