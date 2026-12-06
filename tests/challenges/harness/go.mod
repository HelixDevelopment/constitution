module github.com/vasic-digital/constitution/tests/challenges/harness

go 1.25.0

require digital.vasic.challenges v0.0.0

require gopkg.in/yaml.v3 v3.0.1 // indirect

replace digital.vasic.challenges => ../../../submodules/challenges
