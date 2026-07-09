(schema
  (field simulation.timeout
    (required #t)
    (type integer)
    (merge forbid))

  (field model.version
    (required #f)
    (type string))

  (field model.runtime
    (required #f)
    (type symbol))

  (field simulation.scenario-set
    (required #f)
    (type symbol)))