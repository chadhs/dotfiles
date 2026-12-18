"""Run discovered unittest cases across parallel shards for CI."""

from concurrent.futures import ProcessPoolExecutor
import io
import os
import sys
import time
import unittest


def _iter_tests(suite):
    for item in suite:
        yield from _iter_tests(item) if isinstance(item, unittest.TestSuite) else (item,)


def _run_shard(start_dir, index, workers):
    loader = unittest.TestLoader()
    cases = list(_iter_tests(loader.discover(start_dir, pattern="test_*.py")))
    if loader.errors:
        return None, "\n".join(loader.errors) + "\n", False, 0, 0
    ids = tuple(case.id() for case in cases)
    shard = cases[index::workers]
    if not shard:
        return ids, "", True, 0, 0
    buf = io.StringIO()
    result = unittest.TextTestRunner(stream=buf, verbosity=2).run(unittest.TestSuite(shard))
    ok = result.wasSuccessful() and result.testsRun == len(shard)
    return ids, buf.getvalue(), ok, result.testsRun, len(result.skipped)


def main():
    if len(sys.argv) != 2:
        sys.exit("usage: parallel_unittest.py <start-dir>")
    start_dir = os.path.abspath(sys.argv[1])
    workers = min(4, os.cpu_count() or 1)
    started = time.monotonic()

    with ProcessPoolExecutor(max_workers=workers) as pool:
        results = list(pool.map(_run_shard, [start_dir] * workers, range(workers), [workers] * workers))

    for ids, output, *_ in results:
        if ids is None:
            sys.stderr.write(output)
            return 1

    discovered = {ids for ids, *_ in results}
    if len(discovered) != 1 or not next(iter(discovered)):
        sys.exit(f"ERROR: discovery mismatch or zero tests in {start_dir}")

    sys.stderr.writelines(r[1] for r in sorted(results, key=lambda r: not r[2]))
    expected = len(next(iter(discovered)))
    ran = sum(r[3] for r in results)
    skipped = sum(r[4] for r in results)
    ok = all(r[2] for r in results) and ran == expected
    if ran != expected:
        print(f"ERROR: expected {expected} tests, ran {ran}", file=sys.stderr)
    skip = f" (skipped={skipped})" if skipped else ""
    status = "OK" if ok else "FAILED"
    print(f"Total: ran {ran} tests in {time.monotonic() - started:.2f}s ({workers} workers) - {status}{skip}", file=sys.stderr)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
