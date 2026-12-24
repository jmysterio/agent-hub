# Status: approved 2026-12-24
# Epic: Ponytail audit fixes (story 2 of 5)
# Visual: no (Agent Hub has no screens)
# Security: yes (it decides who can change main)
# Labels: needs-approval, sensitive-change
# Out of scope: stopping someone who sets out to get around it (it's a seat belt, not a lock); repos with only AGENT-HUB.md (push-guard-shim, in the Backlog)
# Sensitive (DEVOPS.md list): yes, git hooks: devops/claude-global/hooks/git-guard.sh. Waits for the owner's okay.
# Branch: feature/ponytail-audit-fixes off the open release branch (the epic's branch)
# Files: devops/claude-global/hooks/git-guard.sh, devops/claude-global/hooks/test-git-guard.sh
# From: the Ponytail audit of Agent Hub, 2026-12-24, finding 3: 34 commands fed to the real hook
# Why: git push origin "main" gets through because of the quotes, while a harmless push followed by "git checkout main" is blocked. Nothing else guards Agent Hub's main.
# Okufre's call (a guess, not the owner's): the guard looks at each command in a line on its own, split at "&&", ";" and "|", and drops the quotes around a word before it compares.
# Okufre's call (a guess): merging through "gh api" asks first, the same as "gh pr merge" does today. It isn't blocked, because Justin merges feature pull requests that way.
# After the release: the owner runs devops/claude-global/update-my-pc.ps1 on the PC, or the old guard stays there.
# Definition of done: see "Definition of done" in agents/solution-architect.md

Feature: The push guard reads commands the way git does
  As the owner of my repos
  I want the push guard to stop every ordinary way of writing a push to main, and nothing else
  So that main stays safe and the guard doesn't get in the way of normal work

  Scenario Outline: A push to main is blocked however it's written
    Given a repo with DEVOPS.md, on a feature branch
    When Claude runs <command>
    Then the guard blocks it and says main only changes through an approved pull request

    Examples:
      | command                      |
      | git push origin "main"       |
      | git push origin 'main'       |
      | git push origin "HEAD:main"  |
      | git push --all origin        |

  Scenario Outline: Force pushes and skipped hooks are blocked however they're written
    Given any repo
    When Claude runs <command>
    Then the guard blocks it and names the rule

    Examples:
      | command                      |
      | git push origin "+feature/x" |
      | git commit -n -m "wip"       |
      | git commit -nm "wip"         |

  Scenario: Merging through the GitHub API asks me first
    Given any repo
    When Claude runs "gh api -X PUT repos/me/app/pulls/5/merge"
    Then I'm asked first, the same as for "gh pr merge 5"

  Scenario Outline: Harmless commands go through
    Given a repo with DEVOPS.md, on a feature branch
    When Claude runs <command>
    Then the guard lets it through

    Examples:
      | command                                             |
      | git push -u origin feature/x && git checkout main   |
      | git fetch origin main && git push -u origin feature/x |
      | git commit -m "docs: never use --no-verify"         |

  Scenario: A bad command after a good one is still blocked
    Given a repo with DEVOPS.md, on a feature branch
    When Claude runs "git push origin feature/x && git push origin main"
    Then the guard blocks it

# Test script
# 1-5. Automated: one case per command in devops/claude-global/hooks/test-git-guard.sh, named after its scenario, each new one seen failing on today's guard first.
