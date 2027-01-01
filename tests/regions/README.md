# Region permission tests
Runs on a throwaway local Postgres 16, never on a real database.

    REPO=$(cd ../.. && pwd) ./db.sh seed.sql tlib.sql seed2.sql matrix.sql run.sql
    psql -h /tmp -p 5544 -U postgres -d t -c "select who, what, want, got from tst.r where left(got,1) <> want"

No rows means every check passed. The checks are listed in matrix.py; `python3 matrix.py > matrix.sql` rebuilds them.
