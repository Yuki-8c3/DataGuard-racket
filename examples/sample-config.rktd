(extends "base.rktd")
(include "city-scene.rktd")
(reference "standard/resource/gpu-1.rktd")

(model
  (version "v1.2")
  (runtime torch))

(simulation
  (scenario-set city)
  (timeout 3600)
  (retry 3))
