! Uses the .mod files that come with Flang
module shapes
  use, intrinsic :: iso_c_binding, only: c_int, c_double, c_ptr
  use, intrinsic :: iso_fortran_env, only: int64, real64, output_unit
  implicit none
  type, abstract :: shape
    integer(int64) :: id = 0_int64
  contains
    procedure(area_interface), deferred :: area
  end type
  type, extends(shape) :: circle
    real(real64) :: radius
    real(10), allocatable :: extended(:)
  contains
    procedure :: area => circle_area
  end type
  abstract interface
    function area_interface(self) result(area)
      import :: shape, real64
      class(shape), intent(in) :: self
      real(real64) :: area
    end function
  end interface
contains
  function circle_area(self) result(area)
    class(circle), intent(in) :: self
    real(real64), parameter :: pi = acos(-1.0_real64)
    real(real64) :: area
    area = pi * self%radius ** 2
  end function
end module

program main
  use shapes
  use ieee_arithmetic
  use ieee_exceptions
  use omp_lib
  implicit none
  type(circle) :: c
  logical :: flag
  real(c_double) :: x(10)
  integer(c_int) :: i
  c%radius = 2.0_real64
  call ieee_get_flag(ieee_overflow, flag)
  !$omp parallel do private(i) schedule(static) reduction(+:x)
  do i = 1, 10
    x(i) = omp_get_thread_num() + c%area() ! trailing comment
  end do
  if (ieee_is_nan(x(1))) write (output_unit, '(a, i0)') "NaN \ ", int(z'ff', int64)
end program
