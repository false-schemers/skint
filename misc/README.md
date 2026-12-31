# SKINT Miscellania
                         
This directory contains miscellaneous SKINT files. 

The `nmakefile` is a make file for Microsoft NMAKE. To use it, first open Visual Studio IDE
and select the `Visual Stidio Command Prompt` tool from the `Tools` menu (for 64-bit tools,
press Start and type `x64 Native Tools Command Prompt for VS 2022` or whichever version you have). 
A terminal window will open. Switch to it and enter the following commands (it is assumed that your SKINT 
distributive is located at `C:\Users\Gwendolyn\Documents\skint_dist` – change it before proceeding):

```
pushd C:\Users\Gwendolyn\Documents\skint_dist
nmake /f misc\nmakefile
nmake /f misc\nmakefile test
nmake /f misc\nmakefile install
```

The executable will be installed into the `skint\bin` subdirectory of your Home directory.
If this is not what you want, just copy it manually wherever you wish.

If you'd like to build a version of the Skint executable with additional options,
you may replace the `nmake /f misc\nmakefile` with any combination of the `OPT_TOWER=1`,
`OPT_UNICODE=1`, `OPT_ENHTTY=1`, and `OPT_THREADS=1` options, e.g.:

```
nmake /f nmakefile OPT_TOWER=1
nmake /f nmakefile OPT_UNICODE=1 OPT_ENHTTY=1
nmake /f nmakefile OPT_TOWER=1 OPT_UNICODE=1 OPT_ENHTTY=1
```

The first one adds support for the full numerical tower, the seconds one adds Unicode support, 
as well as support for Unicode input/output when using the console/terminal in REPL mode,
the last one adds all of the above. `OPT_THREADS=1` adds support for threads and `(srfi 18)`.

