create table tst.r as select *, tst.try(who,q) as got from tst.t;
