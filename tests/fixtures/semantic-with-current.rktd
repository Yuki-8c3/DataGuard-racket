(include "semantic-include.rktd")
(reference "semantic-reference.rktd")
(extends "semantic-base.rktd")

(model
  (version "v1.2")
  (runtime torch))

(simulation
  (scenario-set city)
  (timeout 3600))