![Version](https://img.shields.io/static/v1?label=autoxds4mac&message=0.1.0&color=brightcolor)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](https://opensource.org/licenses/MIT)
[![Bash](https://img.shields.io/badge/Bash-3.2+-4EAA25.svg)](https://www.gnu.org/software/bash/)

# autoxds4mac

`autoxds4mac` is a port of the SSRL `autoxds` data-processing scripts from tcsh
on Linux to bash on macOS. One command takes a set of X-ray diffraction images
through indexing, integration, and scaling with XDS, and then through
POINTLESS, AIMLESS, and TRUNCATE to merged structure-factor amplitudes in an
MTZ file. The scripts are for macromolecular crystallographers who collect data
at SSRL or with similar detectors and want to process the data on a Mac after data collection.
This package is useful when you need to reprocess data long after it has been removed from SSRL's SMB server, or if you have been asked to remove your images from SSRL's SMB server because their global free disk space is getting too low.

## Features

- Process a whole data set with one command that needs only the name of the
  first image.
- Can pass 
- Run with the bash 3.2 that ships with macOS, so you do not need to install
  tcsh or a newer bash.
- Read image headers with `getImgHeader.py`, a Python stand-in for the SSRL
  `getImgHeader` program, which exists only as a Linux binary.
- Handle Pilatus mini-CBF images, Eiger HDF5 master files, and ADSC Quantum
  images.
- Select the Durin plugin that matches your `xds_par` binary (Apple silicon or
  Intel) when you process Eiger HDF5 data.
- Scale several data sets together with `multiscale.sh`, with BLEND as an
  option for checking isomorphism.
- Attempt SAD or MAD phasing with SHELXC, SHELXD, and SHELXE through the
  `-sad` and `-mad` options.
- Check for the required helper programs before any directory is created, and
  list the ones that are missing.

## Prerequisites

| Requirement | Purpose | Notes |
|:------------|:--------|:------|
| macOS on Apple silicon or Intel | Operating system | The scripts also run on Linux. |
| bash 3.2 or newer | Runs the scripts | Ships with macOS as `/bin/bash`. |
| [XDS](https://xds.mr.mpg.de/) | `xds_par` and `xscale_par` | Expected in `/usr/local/bin`. |
| [CCP4 9](https://www.ccp4.ac.uk/) | `pointless`, `aimless`, `truncate`, `mtzdmp`, `mtz2various`, `blend`, and the SHELX programs | Expected in `/Applications/ccp4-9.0/ccp4-9/bin`. |
| Python 3 | Runs `getImgHeader.py` | Mini-CBF and ADSC images need no extra modules. |
| [h5py](https://www.h5py.org/) | Reads Eiger HDF5 master files | Needed only for HDF5 data. |
| Durin or Neggia plugin | Lets XDS read HDF5 images | Needed only for HDF5 data. Expected in `/usr/local/lib64`. |
| Perl, awk, sed, and bc | Used by the helper scripts | All ship with macOS. |

The SHELX programs (`shelxc`, `shelxd`, and `shelxe`) are needed only for the
`-sad` and `-mad` options.

## Installation

The tutorial below takes you from an empty Mac to your first processed dataset.
You can skip any step that you have already completed.

### Step 1. Install XDS

XDS is free for academic users. Follow the macOS instructions on the
[XDSwiki installation page](https://wiki.uni-konstanz.de/xds/index.php/Installation).
Choose the package that matches your processor. The native Apple silicon
package is faster than the Intel package on an Apple silicon Mac.

Check that the shell can find the program and note its processor type.

```bash
which xds_par
file -L "$(which xds_par)"
```

The second command reports `arm64` for the Apple silicon build and `x86_64` for
the Intel build.

### Step 2. Install CCP4

Download CCP4 9 from the [CCP4 download page](https://www.ccp4.ac.uk/download/)
and install it in `/Applications`. The scripts expect the programs in
`/Applications/ccp4-9.0/ccp4-9/bin`. If your copy is elsewhere, set the
`CCP4_BIN` variable described under [Configuration](#configuration).

You do not need to source the CCP4 setup file yourself. Each script sources
`ccp4.setup-sh` from that directory when `pointless` is not already on your
`PATH`.

### Step 3. Install the HDF5 plugin (Eiger data only)

Skip this step if you only process CBF or ADSC images.

Download the Durin plugin for your processor from the macOS section of the
[XDSwiki installation page](https://wiki.uni-konstanz.de/xds/index.php/Installation)
and place it in `/usr/local/lib64`.

| Build of `xds_par` | Plugin file |
|:-------------------|:------------|
| Apple silicon (`arm64`) | `durin-plugin-Apple-arm64.so` |
| Intel (`x86_64`) | `durin-plugin.so` |

```bash
sudo mkdir -p /usr/local/lib64
sudo mv ~/Downloads/durin-plugin-Apple-arm64.so /usr/local/lib64/
sudo xattr -d com.apple.quarantine /usr/local/lib64/durin-plugin-Apple-arm64.so
```

The plugin has to match the processor type of `xds_par`, not the processor of
the Mac. An Intel `xds_par` cannot load an `arm64` plugin.

Then install h5py so that `getImgHeader.py` can read the master file.

```bash
python3 -m pip install h5py
```

### Step 4. Get the scripts

Clone the repository into a folder of your choice. This tutorial uses
`~/software`.

```bash
mkdir -p ~/software
cd ~/software
git clone https://github.com/MooersLab/autoxds4mac.git
cd autoxds4mac
chmod +x autoxds.sh multiscale.sh autoxdsfiles/*
```

Keep the `autoxdsfiles` folder beside `autoxds.sh`. The scripts look there for
their helper programs.

| Item | Content |
|:-----|:--------|
| `autoxds.sh` | Processes one data set. |
| `multiscale.sh` | Scales several data sets together. |
| `autoxdsfiles/getImgHeader.py` | Reads the image header. |
| `autoxdsfiles/find_img.pl`, `calc_origin.pl`, and `get_resolution.awk` | SSRL helper scripts that the two main scripts call. |
| `autoxdsfiles/solve_structure_lite` | Runs the SAD or MAD phasing. |
| `*.tcsh.orig` | The original SSRL tcsh scripts, kept for reference. |
| Other files in `autoxdsfiles` | SSRL utilities and template input files that the bash scripts do not call. They are included unchanged. |

### Step 5. Add the scripts to your PATH

Add this line to `~/.zshrc`, and then open a new terminal window.

```bash
export PATH="$HOME/software/autoxds4mac:$PATH"
```

### Step 6. Check the installation

Print the help text.

```bash
autoxds.sh -help
```

If `xds_par` cannot be found, the script says so and stops. See
[Troubleshooting](#troubleshooting).

## Usage

### Process one data set

Change to the directory where you want the results. Give `autoxds.sh` the path
to the first image of the data set.

```bash
cd ~/data/lysozyme
autoxds.sh images/lyso_1_0001.cbf
```

The script creates the folder `lyso_1_xds` in the current directory and writes
everything there. An existing `lyso_1_xds` folder is renamed to
`lyso_1_xds_old` first.

For Eiger data, give the master file.

```bash
autoxds.sh images/lyso_2_master.h5
```

### Supply what you know about the crystal

Supply the unit cell and the space group number together to use them for
indexing and integration.

```bash
autoxds.sh images/lyso_1_0001.cbf -cell 78.9 78.9 37.0 90 90 90 -symm 96
```

Process part of a data set, set the resolution limits, and keep the Friedel
mates apart for anomalous data.

```bash
autoxds.sh images/lyso_1_0001.cbf -last 180 -highres 1.8 -lowres 30 -friedel false
```

### Options of autoxds.sh

Invoke a list of options by entering `autoxds.sh -help`.

| Option | Argument | Description |
|:-------|:---------|:------------|
| `-last` | image number | Last image to process. Defaults to the last image in the directory. |
| `-cell` | a b c alpha beta gamma | Unit cell constants. |
| `-symm` | space group number | Used for indexing and integration only when the cell is also given. Otherwise, it is used only for scaling with XSCALE. |
| `-highres` | resolution in Å | High-resolution limit. Defaults to no limit. |
| `-lowres` | resolution in Å | Low-resolution limit. Defaults to 40 Å. |
| `-isigma` | I/sigma(I) cutoff | Applied after a first round of scaling to choose the resolution limit. |
| `-friedel` | `true` or `false` | Use `false` for anomalous data. Defaults to `true`. |
| `-merge` | `true` or `false` | Use `false` for unmerged output from XSCALE. Defaults to `true`. |
| `-full` | none | Integrate a second time with the refined parameters from CORRECT. |
| `-wait` | seconds | Wait for images that are still being collected. Defaults to the exposure time plus 10 seconds. |
| `-sad` | none | Attempt SAD phasing after scaling. |
| `-mad` | none | Process the other wavelengths and attempt MAD phasing. |
| `-help` | none | Print the help text. |

### Find the results

All output is in the `<name>_xds` folder.

| File | Content |
|:-----|:--------|
| `<name>_xds.log` | Screen output of XDS and XSCALE. Check this file for the job status. |
| `XDS.INP` | Input used for integration. `XDS_INDEX.INP` is the copy used for indexing. |
| `IDXREF.LP`, `INTEGRATE.LP`, `CORRECT.LP` | Detailed XDS results. |
| `XDS_ASCII.HKL` | Integrated and scaled intensities from XDS. |
| `<name>_xds.mtz` | Intensities from POINTLESS. This file is the input for `multiscale.sh`. |
| `<name>_aimless.mtz` and `<name>_aimless.log` | Scaled and merged data from AIMLESS and its statistics. |
| `<name>_truncate.mtz` | Structure-factor amplitudes from TRUNCATE. |
| `*.com` | The CCP4 commands that were run. You can edit and rerun them. |

To convert the data for SHELX or CNS, edit `XDSCONV.INP` in the output folder
and run `xdsconv` there.

### Scale several data sets together

Run `multiscale.sh` in the directory that holds the `<name>_xds` folders. The
results go into the folder `merge`.

```bash
cd ~/data/lysozyme
multiscale.sh
```

Choose the data sets yourself, and set the resolution limit.

```bash
multiscale.sh -data lyso_1_xds -data lyso_2_xds -highres 2.0 -mergedir merge12
```

Invoke a list of options by entering `multiscale.sh -help`.

| Option | Argument | Description |
|:-------|:---------|:------------|
| `-dir` | directory | Where the `<name>_xds` folders are. Defaults to the current directory. |
| `-mergedir` | directory | Where the results are stored. Defaults to `merge`. |
| `-data` | `<name>_xds` folder | One data set to include. Repeat the option for each data set. |
| `-symm` | space group number | Only data sets with this space group are merged. |
| `-highres` | resolution in Å | High-resolution limit. Defaults to no limit. |
| `-isigma` | I/sigma(I) cutoff | Used to choose the resolution limit. |
| `-friedel` | `true` or `false` | Use `false` for anomalous data. Defaults to `true`. |
| `-iso` | percentage | Largest tolerable linear cell variation. With this option, BLEND analyzes and combines the data. |
| `-help` | none | Print the help text. |

### Attempt SAD or MAD phasing

Add `-sad` to phase from one anomalous data set.

```bash
autoxds.sh images/se_1_0001.cbf -friedel false -sad
```

For MAD, name the data sets `<name>_E1`, `<name>_E2`, and `<name>_E3` for the
peak, high-energy remote, and inflection wavelengths. Run the command on the
first one. The script processes the other two and then runs the phasing.

```bash
autoxds.sh images/se_E1_0001.cbf -friedel false -mad
```

The phasing step searches for 8 sulfur sites with 50 tries. To change these
values, run `solve_structure_lite` yourself on the output of a finished job.

```bash
~/software/autoxds4mac/autoxdsfiles/solve_structure_lite \
    se_1_xds/se_1_truncate.mtz -anomatom Se -natom 6 -ntry 200
```

The minimum distance between sites stays at the 1.5 Å chosen for sulfur
whatever atom you name. Edit `MIND` in `shelxc.com` to change it.

## Configuration

No configuration is required when XDS, CCP4, and the plugin are in the default
locations. To use other locations, set these environment variables in
`~/.zshrc` or in front of a command.

| Variable | Description | Default |
|:---------|:------------|:--------|
| `XDS_BIN` | Directory that holds `xds_par` and `xscale_par`. Used when they are not on your `PATH`. | `/usr/local/bin` |
| `CCP4_BIN` | Directory that holds the CCP4 programs and `ccp4.setup-sh`. Used when `pointless` is not on your `PATH`. | `/Applications/ccp4-9.0/ccp4-9/bin` |
| `XDS_HOME` | Directory that holds the helper scripts. | `autoxdsfiles` beside the script |
| `GETIMGHEADER` | Program that reads the image header. | `getImgHeader.py` in `XDS_HOME` |
| `XDS_PLUGIN_DIR` | Directory that holds the HDF5 plugins. | `/usr/local/lib64` |
| `XDS_H5_PLUGIN` | Full path of the HDF5 plugin. Overrides the automatic choice. | Durin plugin that matches `xds_par` |
| `SHELX_BIN` | Directory that holds the SHELX programs, when they are not with CCP4. | not set |

For example, use the Neggia plugin for one run.

```bash
XDS_H5_PLUGIN=/usr/local/lib64/dectris-neggia-Apple-arm64.so \
    autoxds.sh images/lyso_2_master.h5
```

### Differences from the SSRL scripts

- The image header is read once per run instead of fourteen times.
- `MAXIMUM_NUMBER_OF_PROCESSORS` is at least 1. The original formula gives 0
  on a computer with fewer than 8 cores.
- A leading zero in the `-last` value is ignored, so `0090` means 90.
- A relative path to an HDF5 master file works.
- `-mad` reruns `autoxds.sh` itself instead of a command named `autoxds`.
- For Eiger data, `getImgHeader.py` keeps the fractional part of the beam
  center, uses the omega axis when phi does not rotate, and multiplies the
  number of images by the number of triggers.

### Limitations

- MARCCD and R-AXIS images are not supported, because `getImgHeader.py` does
  not read them.
- The beam center follows the SSRL conventions in `calc_origin.pl`. For
  Pilatus data, the Y coordinate is flipped unless the image header carries
  the `SSRL_2.0` tag. Compare `ORGX` and `ORGY` in `XDS.INP` with values that
  you trust when you process data from another beamline.
- Pilatus detectors whose header name is not exactly `PILATUS`, such as
  `PILATUS3`, are not recognized.

## Troubleshooting

| Message or symptom | Remedy |
|:-------------------|:-------|
| `xds_par cannot be found on this computer` | Put XDS on your `PATH` or set `XDS_BIN`. |
| `the following helper programs ... cannot be found` | Keep `autoxdsfiles` beside `autoxds.sh`, or set `XDS_HOME`. |
| macOS reports that it cannot verify `xds_par` or a plugin | Remove the quarantine flag with `sudo xattr -d com.apple.quarantine <file>`. |
| `reading HDF5 master files needs the h5py module` | Run `python3 -m pip install h5py`. |
| `Warning: the HDF5 plugin ... does not exist` | Install the plugin in `/usr/local/lib64` or set `XDS_H5_PLUGIN`. |
| `Autoindex failed catastrophically` | Read `IDXREF.LP`. Supply `-cell` and `-symm`, or edit `XDS.INP` and run `xds_par` by hand. |
| `The detector is not recognized.` in `XDS.INP` | The detector is not one that `calc_origin.pl` knows. See [Limitations](#limitations). |


## Pro Tip

I map script names to the aliases `axds` and `mscale` to reduce typing.

Example for my setup; customize for yours.

```bash
alias axds='~/software/autoxds/autoxds.sh'
alias mscale='~/software/autoxds/multiscale.sh'
```

## Contributing

Contributions are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md)
for guidelines on how to submit issues, feature requests, and pull requests.
All participants are expected to follow the
[Code of Conduct](CODE_OF_CONDUCT.md).

## Citation

If you use autoxds4mac in your work, please cite it as described in
[CITATION.md](CITATION.md). Please also cite XDS and the CCP4 and SHELX
programs that did the processing.

## License

The project is licensed under the MIT License. See the [LICENSE](LICENSE) file
for details. The scripts are derived from the SSRL `autoxds` scripts, which
are copyright 2004 by The Board of Trustees of the Leland Stanford Junior
University. The Stanford copyright, disclaimer, and permission notices are
kept in the LICENSE file. The port is copyright 2026 by Blaine Mooers and the
Board of Regents of the University of Oklahoma Health Sciences Center.

## Update table

| Version | Changes                                                      | Date              |
|:---------|:--------------------------------------------------------------|:-------------------|
| 0.1.0   | Initiate project. Added badges, funding, and this update table. | 2026 December 01  |

## Sources of funding

- NIH: R01 CA242845
- NIH: R01 AI088011
- NIH: P30 CA225520 (PI: R. Mannel)
- NIH: P20 GM103640 and P30 GM145423 (PI: A. West)

## Acknowledgments

- Ana Gonzalez, Yingssu Tsai, and their colleagues at the Stanford Synchrotron
  Radiation Lightsource (SSRL) wrote the original `autoxds`, `multiscale`, and helper
  scripts.
- [XDS](https://xds.mr.mpg.de/) by Wolfgang Kabsch does the indexing,
  integration, and scaling.
- [CCP4](https://www.ccp4.ac.uk/) supplies POINTLESS, AIMLESS, TRUNCATE, and
  BLEND.
- [SHELX](https://shelx.uni-goettingen.de/) by George Sheldrick does the
  experimental phasing.
- [Durin](https://github.com/DiamondLightSource/durin) and
  [Neggia](https://github.com/dectris/neggia) let XDS read HDF5 images.
