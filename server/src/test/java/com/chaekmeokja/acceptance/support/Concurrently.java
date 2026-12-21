package com.chaekmeokja.acceptance.support;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.function.IntFunction;

/**
 * 같은 요청을 스레드 여러 개에서 동시에 보낸다. 모든 스레드가 준비될 때까지 기다렸다가 한꺼번에 출발시켜
 * 요청이 실제로 겹치게 한다(차례로 돌면 동시성 규칙을 확인하지 못한다).
 */
public final class Concurrently {

    private Concurrently() {}

    /** {@code task(i)}를 스레드 {@code threads}개에서 동시에 돌리고 결과를 i 순서로 돌려준다 */
    public static <T> List<T> run(int threads, IntFunction<T> task) {
        ExecutorService pool = Executors.newFixedThreadPool(threads);
        CountDownLatch ready = new CountDownLatch(threads);
        CountDownLatch go = new CountDownLatch(1);
        try {
            List<Future<T>> futures = new ArrayList<>();
            for (int i = 0; i < threads; i++) {
                int index = i;
                futures.add(pool.submit(() -> {
                    ready.countDown();
                    go.await();
                    return task.apply(index);
                }));
            }
            if (!ready.await(10, TimeUnit.SECONDS)) {
                throw new IllegalStateException("스레드가 다 준비되지 않았다");
            }
            go.countDown();
            List<T> results = new ArrayList<>();
            for (Future<T> f : futures) {
                results.add(f.get(30, TimeUnit.SECONDS));
            }
            return results;
        } catch (Exception e) {
            throw new IllegalStateException("동시 요청이 끝나지 않았다", e);
        } finally {
            pool.shutdownNow();
        }
    }
}
