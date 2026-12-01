# Contributing to autoxds4mac

Thank you for considering a contribution to **autoxds4mac**!
The following guidelines help keep the process smooth for everyone.

## Reporting bugs

If you find a bug, please open an issue using the
[bug report template](https://github.com/MooersLab/autoxds4mac/issues/new?template=bug_report.md).

Include:

- A clear, descriptive title.
- Steps to reproduce the problem, with the full command line.
- Expected and actual behavior.
- Your environment (macOS version, processor type, bash version, XDS
  version, CCP4 version, and autoxds4mac version).
- The detector and the image format (mini-CBF, HDF5, or ADSC).
- The output of `autoxdsfiles/getImgHeader.py` on the first image, when the
  problem involves the image header or the beam center.

## Suggesting features

Feature ideas are welcome. Please open an issue using the
[feature request template](https://github.com/MooersLab/autoxds4mac/issues/new?template=feature_request.md).

Describe the problem you want to solve, your proposed solution,
and any alternatives you considered.

## Development setup

1. Fork and clone the repository:

   ```bash
   git clone https://github.com/<your-username>/autoxds4mac.git
   cd autoxds4mac
   ```

2. Install the programs listed under Prerequisites in the
   [README](README.md). XDS and CCP4 are needed to run a data set from start
   to finish.

3. Check the syntax of the scripts after every change:

   ```bash
   bash -n autoxds.sh
   bash -n multiscale.sh
   bash -n autoxdsfiles/solve_structure_lite
   python3 -m py_compile autoxdsfiles/getImgHeader.py
   ```

4. Run the changed script on a small data set and compare `XDS.INP` and the
   `.com` files with those from the unchanged script.

The repository does not have an automated test suite yet. A contribution that
adds one is welcome.

## Pull request process

1. Create a feature branch from `main`:

   ```bash
   git checkout -b feature/your-feature-name
   ```

2. Make your changes in small, focused commits.

3. Run the syntax checks above and at least one data set.

4. Push your branch and open a pull request against `main`.

5. Fill in the pull request template completely.

6. Wait for a maintainer review. Address any feedback promptly.

## Commit message conventions

Use the following format:

```
<type>: <short summary>

<optional body explaining the "why">
```

Types: `feat`, `fix`, `docs`, `style`, `refactor`, `test`, `chore`.

## Code style

- Follow the existing code style in the repository.
- Keep the scripts compatible with bash 3.2, which is the version that ships
  with macOS. Do not use associative arrays, `mapfile`, or the `${var,,}`
  and `${var^^}` expansions.
- Use only the options of `sed`, `awk`, and `grep` that work with both the
  BSD tools on macOS and the GNU tools on Linux.
- Run [ShellCheck](https://www.shellcheck.net/) before submitting when you
  have it installed:

  ```bash
  shellcheck autoxds.sh multiscale.sh autoxdsfiles/solve_structure_lite
  ```

## Code of conduct

This project follows the [Contributor Covenant Code of Conduct](CODE_OF_CONDUCT.md).
By participating, you agree to uphold this code. Please report
unacceptable behavior to blaine-mooers@ou.edu.
