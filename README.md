# Appcircle _Detekt_ component

Runs detekt gradle task

## Required Inputs

- `AC_DETEKT_TASK`: Gradle task name. Specifies detekt task name.
- `AC_DETEKT_OUTPUT_PATH`: Detekt Output Path. If `AC_DETEKT_SAVE_REPORT` variable is set true and this value is not defined, default path (`<ac_module>/build/reports`) will be defined.

## Optional Inputs

- `AC_DETEKT_EXTRA_PARAMETERS`: Scanner Parameters. Extra command line parameters for detekt.
- `AC_DETEKT_SAVE_REPORT`: Save report. Report files will be saved into the artifacts folder if set to true.

## Running tests

Requires [RSpec](https://rspec.info) gem and Ruby standard library (Coverage, REXML). No Gemfile or Bundler needed.

```bash
ruby test/test_main.rb
```

A coverage report is printed at the end of each run.
