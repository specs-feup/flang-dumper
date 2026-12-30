program semantic_error
  use missing_module
  real(16) :: not_supported_on_x86_64
  print *, "text" + 1
end program
