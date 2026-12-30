program warnings
  integer(1), parameter :: overflow = int(300, 1)
  real, parameter :: infinite = exp(1000.0), root = sqrt(-1.0)
  integer :: a(2)
  a(3) = 1
end program
