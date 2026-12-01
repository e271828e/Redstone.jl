# The shortlist of the design study, as Bryson excursions over `present`.
const candidates = [
    "P present"                      => present,
    "A angles 0.1"                   => merge(present, (θ = 0.1, γ = 0.1)),
    "B angles 0.1, q 0.5"            => merge(present, (θ = 0.1, γ = 0.1, q = 0.5)),
    "C angles 0.1, q 0.5, δe 0.15"   => merge(present, (θ = 0.1, γ = 0.1, q = 0.5, δe = 0.15)),
    "D δe 0.1"                       => merge(present, (δe = 0.1,)),
    "E δe 0.07, q 0.5"               => merge(present, (δe = 0.07, q = 0.5)),
]
# A script's arguments keep the designs whose label starts with one of them.
isempty(ARGS) || filter!(c -> any(a -> startswith(c.first, a), ARGS), candidates)
