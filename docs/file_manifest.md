# File Manifest

This document maps the public repository files to the examples and procedures
used in:

**4D Printing Shape Forming of Single-Material Thermoplastic Square Grids by
Layerwise Deposition-Temperature Programming**

## MATLAB Source Code

| File | Purpose |
| --- | --- |
| `Generate_grid_structure.m` | Main parameterized grid generator. It defines grid dimensions, member temperature matrices, layer count, printing parameters, replicate layout, toolpath ordering, and the post-processing step that injects temperature commands. |
| `trajectories_to_gcode.m` | Converts the intermediate trajectory representation into executable G-code using printer templates, extrusion calculations, travel moves, retraction, and priming. |

## Printer Templates

| Directory | Purpose |
| --- | --- |
| `printers/BambuLab_X1C/` | Header, footer, and printer-feature files used for the Bambu Lab X1C profile. This is the active profile in `trajectories_to_gcode.m`. |
| `printers/BambuLab_P1S/` | Equivalent template set for Bambu Lab P1S printing. |

## Representative G-code Files

| Example group | Case | G-code file | Description |
| --- | --- | --- | --- |
| Single-cell examples | Symmetric single cell | `SymmetryGrid.gcode` | Balanced layerwise temperature program for a single-cell grid. |
| Single-cell examples | Antisymmetric single cell | `AntisymmetryGrid_.gcode` | Incompatible neighboring member programming producing a twisted/saddle-like mode. |
| Single-cell examples | Asymmetric single cell | `NosymmetryGrid.gcode` | Non-symmetric member programming producing skewed deformation. |
| 2 x 2 multicell examples | Domed grid | `DomedGrid.gcode` | Multicell program producing coherent global doming. |
| 2 x 2 multicell examples | Corrugated grid | `CorrugatedGrid.gcode` | Multicell program producing alternating peaks and valleys. |
| 2 x 2 multicell examples | Peaked grid | `PeakedGrid.gcode` | Multicell program concentrating deformation near selected regions. |
| Extended-topology examples | 1 x 3 grid | `1_3Grid.gcode` | Elongated grid topology used to test transferability. |
| Extended-topology examples | 2 x 4 grid | `2_4Grid.gcode` | Rectangular multicell topology. |
| Extended-topology examples | 3 x 3 grid | `3_3Grid.gcode` | Largest grid topology included in the validation set. |

## Read-Only Verification Utility

| File | Purpose |
| --- | --- |
| `tools/summarize_gcode_temperature_program.m` | Scans G-code files and reports injected temperature-control blocks, dwell commands, layer markers, and programmed temperature values. |
