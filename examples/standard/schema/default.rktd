(schema
  (field model.version
    (required #t)
    (type string))

  (field model.runtime
    (required #t)
    (type symbol)
    (enum (torch tensorflow)))

  (field simulation.scenario-set
    (required #t)
    (type symbol)
    (enum (city rural)))

  (field simulation.timeout
    (required #t)
    (type integer)
    (min 1)
    (max 86400))

  (field simulation.retry
    (required #f)
    (type integer)
    (min 0)
    (max 10))

  (field resource.gpu
    (required #f)
    (type string)))