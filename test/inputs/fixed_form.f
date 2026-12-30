C     A comment in column one
      PROGRAM FIXED
      INTEGER I, N
      PARAMETER (N = 10)
      REAL A(N)
      COMMON /BLK/ A
      DO 10 I = 1, N
        A(I) = SIN(REAL(I)) +
     &         1.0E0
   10 CONTINUE
C$OMP PARALLEL
      PRINT *, 'It''s "done"', A
C$OMP END PARALLEL
      END
