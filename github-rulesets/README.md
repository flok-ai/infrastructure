# GitHub Rulesets

A minimal ruleset to use as inspiration: give agents freedom to work on their own branches while still protecting production environments, in my case via the `main` branch.

### Give agents own branches

Ruleset denies creation and deletion of all branches, _except_:

- `agent/**/*`
- `claude/**/*`
- `codex/**/*`

### `main` branch protections

_N.B. I've configured bypass for admins, i.e. me._

- Requires signed commits
- Requires pull requests with 1 approval
- Dismisses stale approvals when new commits are pushed
- Allows merge and squash merges, not rebase
- Disallow…
  - delete
  - create
- Block force pushes

#### Can agents merge in practice?

- Every PR into `main` needs one approval from someone other than its author.
- An agent can't merge its own PR, but two agents with different GitHub accounts could approve each other's.
- Pushing new commits to an approved PR clears the approval (`dismiss_stale_reviews_on_push`).
- Admin bypass still lets me merge my own PRs.

### References

- [GitHub Docs: Managing rulesets for a repository](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/managing-rulesets-for-a-repository)
- [GitHub Docs: Available rules for rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets)
- [GitHub Docs: Approving a pull request with required reviews](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/reviewing-changes-in-pull-requests/approving-a-pull-request-with-required-reviews)
