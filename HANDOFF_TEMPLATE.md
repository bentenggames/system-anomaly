# Development Handoff Report — Template

Use this format after every completed milestone or significant development task (see
"Development Handoff Protocol" in `CLAUDE.md`). Save each report as
`docs/handoffs/<YYYY-MM-DD>-<topic>.md`.

The report must be **self-contained**: the reader is a game design advisor who has no
access to the coding session or the repository. Explain terms, give exact numbers, and
link the playable builds.

Be factual, specific and transparent. For every feature, distinguish these four states:

| State | Meaning |
|---|---|
| Implemented | The code exists in the stated commit |
| Tested | An automated test or scripted check exercised it, and it passed |
| Deployed | It is in the published build at the stated URL, and the build stamp was verified |
| Human-playtested | A person (the director) played it and reported back |

- Never claim something works unless it was verified, and say how it was verified.
- Do not omit failed tests, unverified functionality, inconvenient bugs, or deviations from the established design.
- Include meaningful details and exact numbers. Avoid code dumps and lists of trivial file changes.

**Before writing the report:** update `PROJECT_STATUS.md` and `docs/DECISIONS.md` (new approvals, decisions and rejected approaches), so a fresh session can continue from the repository alone.

**Short format (minor changes and balance adjustments).** Use only these sections:
1. what changed;
2. numerical values, before and after;
3. test results, including failures;
4. known issues;
5. deployment status.

---

## 1. Project Status
- Current milestone and completion status
- Current Git branch
- Commit hashes and descriptions
- Pull request and merge status
- Latest playable development URL
- Stable production URL

## 2. Implemented Features
- Every new feature implemented
- How each feature works from the player's perspective
- Important technical implementation details
- Changes to existing functionality
- Features removed, replaced, or deferred

## 3. Gameplay and Balance
- New gameplay mechanics
- Current numerical balance values
- Previous versus updated values
- New abilities, enemies, upgrades, items, and encounters
- Changes to progression, rewards, difficulty, or economy
- Reasons behind significant balance decisions

## 4. Technical Architecture
- New files and systems
- Significant modifications to existing systems
- Dependencies and development tools
- Architectural decisions that affect future development
- Changes to save data or data formats

## 5. Testing and Performance
- Total automated tests and pass/fail results, with the exact commands run
- New regression tests
- Automated playtesting results
- Win rates and other gameplay metrics
- Browser performance and compatibility
- FPS, frame costs, and draw calls where relevant
- Functionality that has not been tested

## 6. Bugs and Known Issues
- Bugs discovered and fixed
- Remaining bugs
- Technical debt
- Performance concerns
- Potential future problems
- Temporary workarounds

## 7. Design Decisions
- Decisions made independently
- Deviations from CLAUDE.md or the director's instructions
- Reasons for those deviations
- Decisions requiring the director's approval
- Alternative approaches considered, if significant
- Rejected approaches and why (also add them to `docs/DECISIONS.md`)

## 8. Documentation and Version Control
- Documentation updated (`CLAUDE.md`, `PROJECT_STATUS.md`, `docs/DECISIONS.md`, `DEVLOG.md`, `README.md`)
- Git commit and merge status
- Deployment status
- Whether the development build matches the latest committed code (state the build stamp checked and how it was verified)

## 9. Recommended Next Steps
- What the director should specifically playtest
- Questions to consider during playtesting
- Outstanding tasks for the current milestone
- Recommended next development milestone
- Dependencies or risks to address before proceeding

## 10. Cumulative Project Status
- Completed milestones
- Current milestone
- Remaining milestones
- Any changes to the original development roadmap
