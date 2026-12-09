"""Reuse the original warmup + ten short cases for an order-reversed thermal control."""
import itertools
import bench

original_cases=bench.cases


def short_cases():
    yield from itertools.takewhile(lambda row:row[0] in ("warmup","code","prose"), original_cases())


if __name__=="__main__":
    bench.cases=short_cases
    bench.main()
