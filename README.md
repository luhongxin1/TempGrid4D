# Temperature-Programmed 4D Printing of Square Grids

This repository contains the MATLAB toolpath generation code, G-code
post-processing code, printer templates, and representative G-code files for
the study:

**4D Printing Shape Forming of Single-Material Thermoplastic Square Grids by
Layerwise Deposition-Temperature Programming**

The repository was prepared to improve the reproducibility of the layerwise
temperature-programmed printing process. In particular, it documents how the
automated MATLAB workflow generates grid toolpaths, converts them to printer
G-code, and inserts nozzle-temperature commands and dwell periods before
extrusion whenever the programmed deposition temperature changes.

## Repository Contents

- `Generate_grid_structure.m` - main MATLAB script for parameterized square-grid
  toolpath generation and layerwise nozzle-temperature programming.
- `trajectories_to_gcode.m` - MATLAB converter from trajectory files to G-code,
  including extrusion, travel, retraction, priming, and printer-header/footer
  handling.
- `printers/` - Bambu Lab X1C and P1S printer templates used by the converter.
- `*.gcode` - representative temperature-programmed G-code files for the
  single-cell and multicell example set.
- `docs/file_manifest.md` - mapping between representative examples and G-code
  files.
- `docs/reproducibility_workflow.md` - step-by-step description of the MATLAB
  and G-code workflow.
- `tools/summarize_gcode_temperature_program.m` - read-only MATLAB utility for
  summarizing injected temperature commands in the representative G-code files.

## Representative G-code Files

| Representative example | File |
| --- | --- |
| Symmetric single-cell grid | `SymmetryGrid.gcode` |
| Antisymmetric single-cell grid | `AntisymmetryGrid_.gcode` |
| Asymmetric/no-symmetry single-cell grid | `NosymmetryGrid.gcode` |
| 2 x 2 domed grid | `DomedGrid.gcode` |
| 2 x 2 corrugated grid | `CorrugatedGrid.gcode` |
| 2 x 2 peaked grid | `PeakedGrid.gcode` |
| 1 x 3 grid | `1_3Grid.gcode` |
| 2 x 4 grid | `2_4Grid.gcode` |
| 3 x 3 grid | `3_3Grid.gcode` |

## Basic Reproduction

1. Open MATLAB in this repository root.
2. Edit the grid dimensions, temperature matrices, and output tag in
   `Generate_grid_structure.m`.
3. Run:

   ```matlab
   Generate_grid_structure
   ```

4. The script writes an intermediate trajectory file, converts it to G-code
   using `trajectories_to_gcode.m`, deletes the temporary trajectory file, and
   rewrites the final G-code with injected temperature-control blocks.

The injected blocks are marked in the G-code as:

```gcode
; --- M109 Injection: Nozzle -> <temperature> C ---
M109 S<temperature>
G4 P<dwell_time_ms>
M106 S255
```

These commands force the nozzle to reach the programmed temperature, hold for
thermal stabilization, and maintain full cooling before the next extrusion path.

## Quick Verification

To summarize the representative G-code files without modifying them, run:

```matlab
run('tools/summarize_gcode_temperature_program.m')
```

The utility reports the number of injected temperature changes, dwell commands,
layer markers, and programmed temperatures found in each `.gcode` file.

More details are provided in `docs/reproducibility_workflow.md`.
