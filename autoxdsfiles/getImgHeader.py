#!/usr/bin/env python3
"""Portable stand-in for the SSRL getImgHeader program.

The SSRL getImgHeader is a Linux x86-64 binary, so it cannot run on macOS.
This script prints the same "KEY   value" lines that autoxds reads, for

    * Pilatus mini-CBF images       (.cbf)
    * Eiger HDF5 master files       (_master.h5, needs the h5py module)
    * ADSC Quantum SMV images       (.img)

MARCCD (.mccd) and R-AXIS images are not supported.

Usage: getImgHeader.py image_file_name

The output was checked line by line against the SSRL binary on synthetic
test images. The deliberate differences from the binary are marked with NOTE.
"""

import os
import re
import sys


def emit(key, value):
    """Print one header item in the column layout of the SSRL program."""
    print("%-22s%s" % (key, value))


def g(value):
    """Format a number the way the SSRL program does (C %g)."""
    return "%g" % float(value)


# --------------------------------------------------------------------------
# Pilatus mini-CBF
# --------------------------------------------------------------------------
def read_cbf_text(path):
    """Return the text part of a CBF file (everything before the image)."""
    marker = b"\x0c\x1a\x04\xd5"
    chunks = []
    total = 0
    with open(path, "rb") as handle:
        while total < 1048576:
            chunk = handle.read(65536)
            if not chunk:
                break
            chunks.append(chunk)
            total += len(chunk)
            if marker in b"".join(chunks[-2:]):
                break
    data = b"".join(chunks)
    end = data.find(marker)
    if end >= 0:
        data = data[:end]
    return data.decode("latin-1")


def cbf_header(path):
    text = read_cbf_text(path)

    def find(pattern):
        match = re.search(pattern, text, re.MULTILINE)
        return match.groups() if match else None

    number = r"([-+]?[0-9.]+(?:[eE][-+]?[0-9]+)?)"

    cutoff = find(r"^#\s*Count_cutoff\s+" + number)
    fast = find(r"X-Binary-Size-Fastest-Dimension:\s*(\d+)")
    slow = find(r"X-Binary-Size-Second-Dimension:\s*(\d+)")
    pixel = find(r"^#\s*Pixel_size\s+" + number + r"\s*m")
    detector = None
    line = find(r"^#\s*Detector:\s*([^\r\n]*)")
    if line:
        name, _, rest = line[0].partition(", S/N")
        serial = rest.split()[0] if rest.split() else None
        detector = (name.strip(), serial)
    wavelength = find(r"^#\s*Wavelength\s+" + number)
    distance = find(r"^#\s*Detector_distance\s+" + number)
    beam = find(r"^#\s*Beam_xy\s+\(\s*" + number + r"\s*,\s*" + number + r"\s*\)")
    exposure = find(r"^#\s*Exposure_time\s+" + number)
    start = find(r"^#\s*Start_angle\s+" + number)
    increment = find(r"^#\s*Angle_increment\s+" + number)

    if pixel is None or fast is None or slow is None:
        sys.exit("getImgHeader.py: %s does not look like a Pilatus mini-CBF image" % path)

    pixel_mm = float(pixel[0]) * 1000.0

    if cutoff:
        emit("OVERLOAD_CUTOFF", g(cutoff[0]))
    emit("SIZE1", slow[0])
    emit("SIZE2", fast[0])
    emit("PIXEL_SIZE", g(pixel_mm))
    if detector:
        emit("DETECTOR", detector[0])
        if detector[1]:
            emit("DETECTOR_SN", detector[1])
    if wavelength:
        emit("WAVELENGTH", g(wavelength[0]))
    if distance:
        emit("DISTANCE", g(float(distance[0]) * 1000.0))
    if beam:
        emit("BEAM_CENTER_X", g(float(beam[0]) * pixel_mm))
        emit("BEAM_CENTER_Y", g(float(beam[1]) * pixel_mm))
    if exposure:
        emit("EXPOSURE TIME", g(exposure[0]))
    if start:
        emit("PHI", "%.4f" % float(start[0]))
        emit("OSC_START", "%.4f" % float(start[0]))
    if increment:
        emit("OSC_RANGE", "%.4f" % float(increment[0]))
    # NOTE: the old SSRL binary never prints HEADER_CONVENTION. autoxds uses
    # that item to pick the newer SSRL beam-centre convention (no flip of Y),
    # so it is printed here when the header carries the SSRL_2.0 tag.
    if "SSRL_2.0" in text:
        emit("HEADER_CONVENTION", "SSRL_2.0")


# --------------------------------------------------------------------------
# Eiger HDF5 master file
# --------------------------------------------------------------------------
def h5_header(path):
    try:
        import h5py
    except ImportError:
        sys.exit(
            "getImgHeader.py: reading HDF5 master files needs the h5py module.\n"
            "Install it with:  python3 -m pip install h5py"
        )

    detector = "/entry/instrument/detector/"
    specific = detector + "detectorSpecific/"
    goniometer = "/entry/sample/goniometer/"

    with h5py.File(path, "r") as h5:

        def get(*names):
            """Return the first dataset found among names, else None."""
            for name in names:
                if name in h5:
                    value = h5[name][()]
                    if isinstance(value, bytes):
                        value = value.decode("latin-1")
                    return value
            return None

        def first(value):
            """First element of an array, or the scalar itself."""
            try:
                return float(value.flat[0])
            except AttributeError:
                return float(value)

        saturation = get(specific + "saturation_value")
        cutoff = get(
            specific + "countrate_correction_count_cutoff",
            specific + "detectorModule_000/countrate_correction_count_cutoff",
        )
        if saturation is not None:
            emit("OVERLOAD_CUTOFF", "%d" % first(saturation))
        elif cutoff is not None:
            emit("OVERLOAD_CUTOFF", "%d" % (first(cutoff) + 1))

        ny = get(specific + "y_pixels_in_detector")
        nx = get(specific + "x_pixels_in_detector")
        if ny is not None:
            emit("SIZE1", "%d" % first(ny))
        if nx is not None:
            emit("SIZE2", "%d" % first(nx))

        pixel = get(detector + "x_pixel_size")
        pixel_mm = None
        if pixel is not None:
            pixel_mm = float("%g" % (first(pixel) * 1000.0))
            emit("PIXEL_SIZE", g(pixel_mm))

        description = get(detector + "description")
        if description is not None:
            emit("DETECTOR", str(description).strip())
        serial = get(detector + "detector_number")
        if serial is not None:
            emit("DETECTOR_SN", str(serial).strip())

        wavelength = get(
            "/entry/instrument/beam/incident_wavelength",
            "/entry/sample/beam/incident_wavelength",
            "/entry/instrument/beam/wavelength",
            "/entry/instrument/monochromator/wavelength",
        )
        if wavelength is not None:
            emit("WAVELENGTH", g(first(wavelength)))

        distance = get(detector + "detector_distance", detector + "distance")
        if distance is not None:
            emit("DISTANCE", g(first(distance) * 1000.0))

        beam_x = get(detector + "beam_center_x")
        beam_y = get(detector + "beam_center_y")
        # NOTE: the SSRL binary drops the fractional part of the beam centre
        # (in pixels) before converting to mm. The full value is kept here.
        if beam_x is not None and beam_y is not None and pixel_mm is not None:
            emit("BEAM_CENTER_X", g(first(beam_x) * pixel_mm))
            emit("BEAM_CENTER_Y", g(first(beam_y) * pixel_mm))

        exposure = get(detector + "frame_time", detector + "count_time")
        emit("EXPOSURE TIME", g(first(exposure)) if exposure is not None else "-1")

        # The SSRL program reads the phi axis when it is present and the
        # omega axis otherwise.
        phi = get(goniometer + "phi")
        phi_range = get(goniometer + "phi_range_average")
        omega = get(goniometer + "omega")
        omega_range = get(goniometer + "omega_range_average")
        if phi is not None:
            start, osc = first(phi), first(phi_range) if phi_range is not None else 0.0
            # NOTE: the SSRL binary stops here. When phi does not rotate but
            # omega does, the omega axis is the scan axis, so use it instead
            # of reporting an oscillation range of zero.
            if osc == 0.0 and omega is not None and omega_range is not None and first(omega_range) != 0.0:
                start, osc = first(omega), first(omega_range)
        elif omega is not None:
            start, osc = first(omega), first(omega_range) if omega_range is not None else 0.0
        else:
            start, osc = 0.0, 0.0
        emit("PHI", "%.4f" % start)
        emit("OSC_START", "%.4f" % start)
        emit("OSC_RANGE", "%.4f" % osc)

        nimages = get(specific + "nimages")
        if nimages is not None:
            total = int(first(nimages))
            # NOTE: the SSRL binary prints nimages alone. A data set collected
            # with several triggers holds nimages x ntrigger images.
            ntrigger = get(specific + "ntrigger")
            if ntrigger is not None and int(first(ntrigger)) > 1:
                total *= int(first(ntrigger))
            emit("NUMBER_OF_IMAGES", "%d" % total)

        thickness = get(detector + "sensor_thickness")
        if thickness is not None:
            emit("SENSOR_THICKNESS", "%.4f" % (first(thickness) * 1000.0))


# --------------------------------------------------------------------------
# ADSC SMV
# --------------------------------------------------------------------------
ADSC_MODELS = {
    6144: "QUANTUM315",
    3072: "QUANTUM315",
    4096: "QUANTUM210",
    2048: "QUANTUM210",
    2304: "QUANTUM4",
    1152: "QUANTUM1",
}


def smv_header(path):
    with open(path, "rb") as handle:
        block = handle.read(512).decode("latin-1")
        match = re.search(r"HEADER_BYTES\s*=\s*(\d+)", block)
        if match and int(match.group(1)) > 512:
            block += handle.read(int(match.group(1)) - 512).decode("latin-1")
    block = block.split("}")[0]

    items = []
    for key, value in re.findall(r"^\s*([A-Za-z0-9_]+)\s*=\s*(.*?);\s*$", block, re.MULTILINE):
        items.append((key, value.strip()))
    values = dict(items)

    emit("OVERLOAD_CUTOFF", values.get("CCD_IMAGE_SATURATION", "65535"))
    try:
        model = ADSC_MODELS.get(int(values.get("SIZE1", "0")))
    except ValueError:
        model = None
    for key, value in items:
        # The detector name is derived from the image size below
        if key == "DETECTOR" and model:
            continue
        emit(key, value)
    if "TIME" in values:
        emit("EXPOSURE TIME", g(values["TIME"]))
    if model:
        emit("DETECTOR", "ADSC " + model)


# --------------------------------------------------------------------------
def main():
    if len(sys.argv) != 2:
        sys.exit("Usage: %s imag_file_name" % os.path.basename(sys.argv[0]))
    path = sys.argv[1]
    if not os.path.isfile(path):
        sys.exit("getImgHeader.py: cannot open %s" % path)

    with open(path, "rb") as handle:
        magic = handle.read(16)

    if magic.startswith(b"\x89HDF"):
        h5_header(path)
    elif magic.startswith(b"###CBF"):
        cbf_header(path)
    elif magic.lstrip().startswith(b"{"):
        smv_header(path)
    else:
        sys.exit(
            "getImgHeader.py: the format of %s is not supported "
            "(supported: Pilatus mini-CBF, Eiger HDF5 master, ADSC SMV)" % path
        )


if __name__ == "__main__":
    main()
