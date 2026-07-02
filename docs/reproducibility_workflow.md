# Reproducibility Workflow

This document describes the layerwise temperature-programmed printing pipeline
used to generate the representative G-code files in this repository.

## 1. Define the Grid and Temperature Program

The main entry point is:

```matlab
Generate_grid_structure
```

The first section of the script defines:

- grid dimensions `N` and `M`;
- bottom-half and top-half nozzle temperature matrices for X-direction members:
  `temps.X_BOT` and `temps.X_TOP`;
- bottom-half and top-half nozzle temperature matrices for Y-direction members:
  `temps.Y_BOT` and `temps.Y_TOP`;
- node temperature `node_temp`;
- member length, node width, layer height, number of bottom/top layers, line
  width, and number of parallel paths;
- feedrate, dwell time, replicate count, replicate spacing, and bed-center
  placement.

For an `N` by `M` grid, the required temperature-matrix sizes are:

```text
temps.X_TOP and temps.X_BOT: (M + 1) by N
temps.Y_TOP and temps.Y_BOT: M by (N + 1)
```

This makes the programmed deposition temperature explicit for each horizontal
and vertical member in the lower and upper halves of the printed thickness.

## 2. Generate the Intermediate Toolpath File

For each layer, `Generate_grid_structure.m` writes a temporary trajectory file.
Each independent extrusion path starts with the number of vertices, followed by
rows of:

```text
x y z feedrate layer_height
```

Nodes are written as square loop paths. Members are written as parallel zig-zag
paths in either the X or Y direction. The script records a temperature value for
every independent extrusion path in `global_path_temps`.

Within a layer, rods are sorted by target temperature. Odd and even layers use
opposite temperature ordering to reduce unnecessary temperature switching
between adjacent layers.

## 3. Convert Toolpaths to Base G-code

The script then calls:

```matlab
trajectories_to_gcode(temp_file, output_gcode)
```

This converter:

- reads the trajectory file;
- loads the selected printer profile from `printers/BambuLab_X1C/`;
- writes printer header and footer G-code;
- generates travel, retract, and prime moves;
- computes extrusion length from path length, line width, filament diameter,
  layer height, and flow multiplier.

The active printer profile is set inside `trajectories_to_gcode.m`:

```matlab
config.printer_profile = 'BambuLab_X1C';
```

## 4. Inject Temperature-Programming Commands

After base G-code generation, `Generate_grid_structure.m` reopens the G-code and
locates the start of every independent extrusion block. It checks that the
number of detected extrusion blocks matches the number of stored target
temperatures in `global_path_temps`.

Whenever the target temperature differs from the current temperature, the script
inserts a marked control block immediately before the next extrusion path,
preferentially at the preceding `;prime` line:

```gcode
; ==================================================
; --- M109 Injection: Nozzle -> <temperature> C ---
M109 S<temperature> ; wait until target nozzle temperature is reached
G4 P<dwell_time_ms> ; dwell for thermal stabilization
M106 S255 ; cooling fan 100%
; ==================================================
```

The dwell time is set in `Generate_grid_structure.m`:

```matlab
dwell_time_ms = 1000;
```

The representative files in this repository are already post-processed and
contain these marked injection blocks.

## 5. Verify Existing G-code Files

Run the read-only summary utility:

```matlab
run('tools/summarize_gcode_temperature_program.m')
```

The utility prints one row per `.gcode` file with:

- number of marked `M109 Injection` blocks;
- total `M109` commands;
- total dwell commands `G4 P...`;
- layer-start markers;
- unique temperatures found in the injected blocks.

This check helps verify that the shared G-code files contain the intended
temperature-programming information.

## 6. Notes for Reuse

- The provided G-code files are representative examples, not universal printer
  presets. Users should check printer-specific start/end code and safety
  limits before printing on another machine.
- The temperature values are tied to the material, printer, nozzle, layer
  height, activation protocol, and calibration used in the associated study.
- For a different material or printer, first recalibrate the temperature-
  dependent shrinkage response, then update the temperature matrices in
  `Generate_grid_structure.m`.
