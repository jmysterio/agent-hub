# From issue: #64
# Status: approved 2026-12-16
# Epic: Agile build process
# Out of scope: GitHub accounts or a GitHub App for agents (owner's decision: no); changing what the release gate trusts
# Sensitive (DEVOPS.md list): none (rulebook text only)
# Branch: feature/agent-name-line off the open release branch (DEVOPS.md)
# Definition of done: see "Definition of done" in agents/solution-architect.md
# Owner's decision (2026-12-16, voice): "each name line should be fine... I'm not going to create multiple GitHub accounts just for my agents because we could have dozens of agents."
# Owner's change (2026-12-16, voice): the name line gives each agent's title in parentheses, "like QA, dev, project manager."
# Signature format: the agent's name, then its role from the team table in AGILE-PROCESS.md section 1 in parentheses, all in bold, the role in title case: **Dan (Project Manager)**, **Okufre (Solution Architect)**, **Jesse (Developer)**, **Hyma (QA)**, **Marie (Design)**, **Justin (Release Manager)**.
# Proposed solution: in AGILE-PROCESS.md section 9, replace "until agents post from an account of their own" with the decision: agents keep posting from the owner's account, and the bold name line is the rule. List the six signatures above in that rule. Add a "Signed" rule with the agent's own signature to every agent file that posts on GitHub and lacks one, and change the ones that already exist (`**Justin (release manager)**` in agents/release-manager.md, `**Okufre (solution architect)**` in agents/project-manager.md) to the new format.
# Okufre's call (a guess, not the owner's): the release gate keeps trusting a `Ponytail review:` comment from the owner's account. The section 9 line says plainly that a name line is a label, not proof.

Feature: The agent name line is the rule
  As the owner of Agent Hub
  I want every agent's GitHub comment to start with its name and its title, with no separate agent accounts
  So that I can tell an agent's words from mine, and see each agent's job, without managing dozens of accounts

  Scenario: The process records the decision
    Given AGILE-PROCESS.md section 9
    When I read the "Every agent signs its words" rule
    Then it says agents post from my account by my choice, with no accounts of their own
    And it says the bold name line is how I tell them apart
    And it gives the format: the agent's name, then its title in parentheses, all in bold, like **Hyma (QA)**

  Scenario: The six signatures
    Given the team table in AGILE-PROCESS.md section 1
    When I read the "Every agent signs its words" rule
    Then it lists these six signatures: **Dan (Project Manager)**, **Okufre (Solution Architect)**, **Jesse (Developer)**, **Hyma (QA)**, **Marie (Design)**, **Justin (Release Manager)**
    And each title in parentheses is that agent's role in the team table

  Scenario: Every posting agent's rulebook says how it signs
    Given the agent files in agents/
    When I read each agent file whose agent posts on GitHub
    Then each has a rule that its comments, issues and pull request descriptions start with its own signature from that list
    And no agent file still shows an old signature in lower case, like **Justin (release manager)**

  Scenario: No promise of agent accounts is left
    Given the rulebooks in this repo
    When I search them for agents getting their own GitHub account
    Then no line says that is planned

# Test script
# 1. The process records the decision: manual: read AGILE-PROCESS.md section 9 -> expect the decision and the format in plain words.
# 2. The six signatures: automated test "The six signatures" (a script finds all six signatures in section 9 and checks each title against the section 1 table).
# 3. Every posting agent's rulebook says how it signs: automated test "Every posting agent's rulebook says how it signs" (a script checks each agent file for its own signature and finds no lower-case old one).
# 4. No promise of agent accounts is left: automated test "No promise of agent accounts is left" (a search for "account of their own" finds nothing).
