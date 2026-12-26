# Vehicles: working notes

Branch `v2/vehicles`. Everything in the Vehicles row of the ownership table in ARCHITECTURE.md.

## How it fits together
- `VehicleFleet` (scene `vehicles.tscn`) is the service `Game.vehicles`. It offers parked cars to somebody on foot,
  takes one out of the world when it is entered (`take_object`) and puts it back where it is left (`place_object`): in the
  world a parked car is one row of a table and costs nothing.
- `CarRide` is the player and one car, from the door to standing beside it again: figure, door, seat, engine, the keys,
  the way out. `CarView` is the camera, behind the car or in the driver's eyes.
- `Car` is a `CarBody` (physics) with `CarModel` (picture), `CarLamps`, `CarVoice`, `CarDamage` and a seat. It does not
  know who drives it.
- `VehicleTraffic` has the cars of others: `TrafficRoads` (which way), `TrafficWay` (the curve ahead, how fast, where to
  swing out), `TrafficDriver` (what somebody at the wheel sees and does), `TrafficFlight` (what he does when a machine
  comes) and `TrafficCar` (moves along the way, no physics).
- Shared by all: `CarRam` (light things give way), `CarWatch` (nobody is run over), `CarRescue` (roof, stuck, water, edge of
  the map), `CarDust` and `CarGlows` (one drawing each for all dust and all lamps).
- Never keep `Game.vehicles`, `Game.weather` ... in a variable over a frame: a service that leaves the scene is replaced
  by its inert default in the same moment.

## Models
- One description per car in `tools/world/kit/cars.py`. `carbody.py` makes the skin (rows of points from sill to roof),
  `sheets.py` cuts windows, doors, grilles and lamps out of it, `thinning.py` takes away corners nobody sees.
- The same functions make the parked car (four levels in one surface) and the driven one (`tools/vehicles/build.py`),
  so that the change from one to the other is not seen. `test_vehicles_parked.gd` compares both.
- The driven car is one mesh with three surfaces (paint, inside, glass) and one for the shadow. Whatever moves is moved
  by the graphics chip: `UV2.x = code + 64 * part`, parts in `car_state.gdshaderinc`; wheels, doors, steering wheel,
  pedals, lever, needles, wipers, lamps and dents are uniforms of the instance. 2 draw calls for the paint and inside,
  1 for the glass, 1 for the shadow.
- Triangles: the player's own car 17-23 k; another car 4.8-6.9 k from 7 / 12 / 16 / 24 m on (LOW to ULTRA), 3.5 k in one
  piece from 24 / 42 / 55 / 70 m, 0.75 k from 75 / 130 / 190 / 260 m. A parked car changes its level by itself: 11-14 k only
  within some 4 to 8 m, then 3.5 k, then 0.75 k.
- When a car body changes: build the kit and the driven models, then tell whoever rebuilds `parts.res` and `horizon.res`:
  `/opt/art/bin/python tools/world/kit/build.py vehicles car_a car_b car_c pickup van utility car_wreck` and
  `/opt/art/bin/python tools/vehicles/build.py car_a car_b car_c pickup van utility`.
- `s8_tables.py` `fleet()` turns some parked cars into the new kinds, `kerbside()` puts cars at the kerb with two wheels on
  the pavement so that others get past. Object numbers must never change: stored days name them.

## Physics
- 60 steps a second, Jolt, one rigid body and four `CarWheel`: three rays feel the ground as a round thing does; spring,
  damper, anti-roll bar; the tyre is a brush whose bristles hold up to the grip of the ground and slide beyond it. That is
  why a parked car does not creep, not even on 30 in 100.
- Kinds in `resources/vehicles/*.tres` with the numbers of ordinary cars: 880 to 1900 kg, 44 to 86 kW, front, rear or all
  wheels. Five gears that change by themselves.
- `CarSteering`: the wheel turns as fast as hands do, less far the faster the car goes, and looks where the car goes when
  the tail breaks away. An arrow held down fully is driven as a smooth bend.
- With nobody's foot on a pedal the car holds itself when it stands, and on a hill the brakes let go only when the engine
  pulls more than the hill (`CarBody._holds()`). The steepest road of the valley is 19 in 100.
- The load on one wheel is limited (`CarWheel.HEAVIEST`). `Engine.time_scale` lengthens the steps: the springs bear about
  five times, at eight the car turns over.
- A body that is moved by hand is swept through whatever lies between in one step. The driver's figure therefore sits in
  the car without a body (`Car.admit()`), and a frozen car uses the static freeze mode.

## Other people
- `CarWatch` asks `Game.population.make_way()` ten times a second for the next 2.6 s of the way, along the bend, or along the
  real motion when the car slides; as long as somebody stands within the distance it needs to stop, the car brakes by itself.
- Traffic: 3 / 5 / 7 / 8 cars, 150 to 330 m from the player when they come and never in sight then. They are parked cars from
  out of sight. They keep 1.4 s behind the one in front, give way to the right and to wider roads, wait before a narrow
  place while somebody comes the other way.
- On foot: a machine nearer than 130 m, or in sight within 240 m, and they brake, each after 0.1 to 2.4 seconds, at the
  side, across the lane or after going back a little; the driver gets out and runs, the car stays open. From the invasion on
  nobody sets out; some cars are strewn over the roads instead.
- In the machine's own game its player looks from above and has to find them on his way: there it is 80 m, or 140 m in sight.
  Who drives away from it hurries on until a leg is within 42 m. People go on leaving the town in the march: they get into a
  car at the kerb, 95 to 300 m from it and in full view (`TrafficFlight.pull_out()`), as many as the level allows.
- A foot flattens a car. Whoever is in it is put beside the foot first. `Events.machine_footfall` comes before the world is
  hit, so a car given back on that event is flattened by the world itself.

## Lamps and sounds
- The player's car: one wide beam for both head lamps (17 bright, 64 m) and one behind when it goes back; brake, tail and
  reversing lamps glow in the shader of the paint. All other cars: `CarGlows` draws the shine of every lamp and the light on
  the road (a fan, `car_glow.gdshader`) in one go. No car but the player's has a real light.
- `CarVoice` calls engine, tyres (dry, loose ground), wind, springs at their end, water, scraping, horn, doors. The files are
  the sound team's; a sound that is missing is silent.

## Damage
- A blow of more than 2 m/s leaves a dent (at most three, 0.32 m deep), a lamp near it goes out, the engine loses health,
  smokes below half and dies below a tenth. A dented car stays the fleet's own within 75 m; farther off the world has it, and
  the fleet remembers the marks (`_marks`) for when somebody comes back, and in a stored day.

## Tests
- `tools/common/test.sh vehicles_`: 48 tests with numbers. `test_core_car_day.gd` (main): a day stored with a car.
- `tools/vehicles/tour.sh --acts=...`: an automatic hand with the real keys in the real valley. Acts `ride` (each kind: in,
  drive, brake, reverse, park, out), `swap`, `road` (`--to=x,z`), `traffic`, `flee`, `fence`, `things`, `wall`, `field`,
  `hill` (the steepest lane), `ahead` (is the world there in time at full speed), `cost` (time the scripts take).
- `res://tests/harness/tour_vehicles_march.tscn`: walks the march as the machine and counts the cars that drive, brake and are
  left in each minute.
- `--fixed-fps 60` and the phone renderer: `--pictures=/abs/folder`.

