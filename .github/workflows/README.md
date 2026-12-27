# Continuous integration

The [checks workflow](ci.yml) runs syntax checks, ShellCheck and isolated tests on pushes and pull requests. PRs into `master` use these same checks through the [release workflow](release.yml), which also tests the portable archive and package installation in disposable containers.

See the [release guide](../../docs/releases/README.md) for rehearsals, branch protection, publishing and recovery. Privileged SSH, firewall and Docker Engine [integration tests](../../docs/hardening.md) remain opt-in.
