#include "server-queue.h"

#include <cstdio>

static server_task decision(server_queue & queue) {
    server_task task(SERVER_TASK_TYPE_DECISION);
    task.id = queue.get_new_id();
    return task;
}

static bool received_failure(server_response_reader & reader) {
    bool timed_out = false;
    auto response = reader.wait_for_all([&] {
        timed_out = true;
        return true;
    });
    auto * error = dynamic_cast<server_task_result_error *>(response.error.get());
    return !timed_out && !response.is_terminated && error && error->err_type == ERROR_TYPE_SERVER &&
           error->err_msg == "Compute error." && !reader.has_next();
}

int main() {
    server_queue queue;
    server_response results;
    server_response_reader single(queue, results, 0);
    server_response_reader batch(queue, results, 0);
    auto startup = decision(queue);
    const int deferred_id = startup.id;
    queue.post(std::move(startup));
    bool drained = false;
    queue.on_new_task([&](server_task && task, bool) {
        queue.defer(std::move(task));
        return true;
    });
    queue.on_update_slots([&] {
        auto waiting = decision(queue);
        const int waiting_id = waiting.id;
        queue.post(std::move(waiting));
        auto pending = queue.terminate_and_take_pending();
        const auto ids = server_task::get_list_id(pending);
        drained = pending.size() == 2 && ids.count(waiting_id) && ids.count(deferred_id);
        single.post_task(decision(queue), true);
        std::vector<server_task> tasks;
        tasks.push_back(decision(queue));
        tasks.push_back(decision(queue));
        batch.post_tasks(std::move(tasks));
    });
    queue.start_loop();
    const bool single_failed = received_failure(single);
    const bool batch_failed = received_failure(batch);
    const auto leftover = queue.terminate_and_take_pending();
    if (!drained || !single_failed || !batch_failed || !leftover.empty()) {
        std::fprintf(stderr, "drain=%d single_error=%d batch_error=%d leftover=%zu\n",
                     drained, single_failed, batch_failed, leftover.size());
        return 1;
    }
    return 0;
}
