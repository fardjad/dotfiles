# omp

[Oh My Pi](https://github.com/can1357/oh-my-pi) is an AI coding agent. An existing `omp` earlier in `PATH` takes precedence.

It links `config.yml` and `models.yaml` into `~/.omp/agent`, replacing the active configuration with the repository versions. Existing non-dangling files are backed up. OMP may write changes to the linked files, so do not store credentials in them.
