#!/bin/bash
# Let an automatic hand use the cars of the valley.
#   tools/vehicles/tour.sh [--acts=ride,road] [--cars=6123] [--to=2300,2360]
#   tools/vehicles/tour.sh --pictures=/abs/folder ...   the same with the phone renderer and pictures
SCENE=res://tests/harness/tour_vehicles.tscn exec "$(dirname "$0")/../tripod/tour.sh" "$@"
