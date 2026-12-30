#include <pthread.h>
#include <stdbool.h>
#include <setjmp.h>
#include <errno.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include "thread_pool_composite_runtime.h"

typedef struct tb_num {
    int64_t value;
    int64_t scale;
} tb_num;

typedef int64_t (*tb_i64_from_i64_task_fn)(int64_t);
typedef int64_t (*tb_i64_from_bool_task_fn)(bool);
typedef int64_t (*tb_i64_task_fn)(void);
typedef bool (*tb_bool_from_i64_task_fn)(int64_t);
typedef bool (*tb_bool_from_bool_task_fn)(bool);
typedef bool (*tb_bool_task_fn)(void);
typedef char* (*tb_string_from_i64_task_fn)(int64_t);
typedef char* (*tb_string_from_bool_task_fn)(bool);
typedef char* (*tb_string_task_fn)(void);
typedef int64_t (*tb_i64_from_string_task_fn)(char*);
typedef bool (*tb_bool_from_string_task_fn)(char*);
typedef bool (*tb_bool_from_int_array_task_fn)(void*);
typedef bool (*tb_bool_from_int_array_array_task_fn)(void*);
typedef char* (*tb_string_from_int_array_task_fn)(void*);
typedef char* (*tb_string_from_int_array_array_task_fn)(void*);
typedef char* (*tb_string_from_string_task_fn)(char*);
typedef int64_t (*tb_i64_from_string_int_array_task_fn)(char*, void*);
typedef bool (*tb_bool_from_string_int_array_task_fn)(char*, void*);
typedef char* (*tb_string_from_string_int_array_task_fn)(char*, void*);
typedef int64_t (*tb_i64_from_string_array_int_array_task_fn)(void*, void*);
typedef bool (*tb_bool_from_string_array_int_array_task_fn)(void*, void*);
typedef char* (*tb_string_from_string_array_int_array_task_fn)(void*, void*);
typedef int64_t (*tb_i64_from_int_array_task_fn)(void*);
typedef int64_t (*tb_i64_from_int_array_array_task_fn)(void*);
typedef int64_t (*tb_i64_from_bool_array_array_task_fn)(void*);
typedef int64_t (*tb_i64_from_bool_array_task_fn)(void*);
typedef bool (*tb_bool_from_bool_array_task_fn)(void*);
typedef bool (*tb_bool_from_bool_array_array_task_fn)(void*);
typedef int64_t (*tb_i64_from_string_array_task_fn)(void*);
typedef bool (*tb_bool_from_string_array_task_fn)(void*);
typedef int64_t (*tb_i64_from_string_array_array_task_fn)(void*);
typedef bool (*tb_bool_from_string_array_array_task_fn)(void*);
typedef char* (*tb_string_from_string_array_task_fn)(void*);
typedef char* (*tb_string_from_string_array_array_task_fn)(void*);
typedef void* (*tb_int_array_task_fn)(void);
typedef void* (*tb_int_array_from_i64_task_fn)(int64_t);
typedef void* (*tb_int_array_from_bool_task_fn)(bool);
typedef void* (*tb_int_array_from_string_task_fn)(char*);
typedef void* (*tb_int_array_from_int_array_task_fn)(void*);
typedef void* (*tb_int_array_from_int_array_array_task_fn)(void*);
typedef void* (*tb_int_array_array_task_fn)(void);
typedef void* (*tb_int_array_array_from_i64_task_fn)(int64_t);
typedef void* (*tb_int_array_array_from_bool_task_fn)(bool);
typedef void* (*tb_int_array_array_from_string_task_fn)(char*);
typedef void* (*tb_int_array_array_from_int_array_task_fn)(void*);
typedef void* (*tb_int_array_array_from_int_array_array_task_fn)(void*);
typedef void* (*tb_string_array_task_fn)(void);
typedef void* (*tb_array_from_array_task_fn)(void*);
typedef tb_num (*tb_num_task_fn)(void);
typedef tb_num (*tb_num_from_num_task_fn)(tb_num);
typedef tb_num (*tb_num_from_i64_task_fn)(int64_t);
typedef tb_num (*tb_num_from_int_array_task_fn)(void*);

extern void* tb_runtime_retain(void* value);
extern void tb_runtime_release(void* value);
extern void tb_runtime_longjmp(void* env, int value);
extern _Thread_local void* __tb_exception_handler;
extern _Thread_local char* __tb_exception_message;

typedef struct tb_future_i64 {
    pthread_mutex_t mutex;
    pthread_cond_t cond;
    int refcount;
    bool done;
    bool failed;
    char* error;
    int64_t result;
} tb_future_i64;

typedef struct tb_future_num {
    pthread_mutex_t mutex;
    pthread_cond_t cond;
    int refcount;
    bool done;
    bool failed;
    char* error;
    tb_num result;
} tb_future_num;

typedef struct tb_future_bool {
    pthread_mutex_t mutex;
    pthread_cond_t cond;
    int refcount;
    bool done;
    bool failed;
    char* error;
    bool result;
} tb_future_bool;

typedef struct tb_future_string {
    pthread_mutex_t mutex;
    pthread_cond_t cond;
    int refcount;
    bool done;
    bool failed;
    char* error;
    char* result;
} tb_future_string;

typedef struct tb_future_int_array {
    pthread_mutex_t mutex;
    pthread_cond_t cond;
    int refcount;
    bool done;
    bool failed;
    char* error;
    void* result;
    void (*release_result)(void*);
} tb_future_int_array;

typedef tb_future_int_array tb_future_int_array_array;
typedef tb_future_int_array tb_future_string_array;

typedef enum tb_task_kind {
    TB_TASK_KIND_I64_FROM_I64 = 1,
    TB_TASK_KIND_I64_FROM_BOOL = 2,
    TB_TASK_KIND_BOOL_FROM_I64 = 3,
    TB_TASK_KIND_BOOL_FROM_BOOL = 4,
    TB_TASK_KIND_STRING_FROM_I64 = 5,
    TB_TASK_KIND_STRING_FROM_BOOL = 6,
    TB_TASK_KIND_I64_FROM_STRING = 7,
    TB_TASK_KIND_BOOL_FROM_STRING = 8,
    TB_TASK_KIND_STRING_FROM_STRING = 9,
    TB_TASK_KIND_I64 = 10,
    TB_TASK_KIND_BOOL = 11,
    TB_TASK_KIND_STRING = 12,
    TB_TASK_KIND_I64_FROM_INT_ARRAY = 13,
    TB_TASK_KIND_I64_FROM_INT_ARRAY_ARRAY = 14,
    TB_TASK_KIND_INT_ARRAY = 15,
    TB_TASK_KIND_INT_ARRAY_FROM_I64 = 16,
    TB_TASK_KIND_INT_ARRAY_FROM_BOOL = 17,
    TB_TASK_KIND_INT_ARRAY_FROM_STRING = 18,
    TB_TASK_KIND_INT_ARRAY_FROM_INT_ARRAY = 19,
    TB_TASK_KIND_INT_ARRAY_FROM_INT_ARRAY_ARRAY = 20,
    TB_TASK_KIND_INT_ARRAY_ARRAY = 21,
    TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_I64 = 22,
    TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_BOOL = 23,
    TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_STRING = 24,
    TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_INT_ARRAY = 25,
    TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_INT_ARRAY_ARRAY = 26,
    TB_TASK_KIND_BOOL_FROM_INT_ARRAY = 27,
    TB_TASK_KIND_BOOL_FROM_INT_ARRAY_ARRAY = 28,
    TB_TASK_KIND_STRING_FROM_INT_ARRAY = 29,
    TB_TASK_KIND_STRING_FROM_INT_ARRAY_ARRAY = 30,
    TB_TASK_KIND_NUM = 31,
    TB_TASK_KIND_NUM_FROM_NUM = 32,
    TB_TASK_KIND_NUM_FROM_I64 = 33,
    TB_TASK_KIND_I64_FROM_BOOL_ARRAY = 34,
    TB_TASK_KIND_BOOL_FROM_BOOL_ARRAY = 35,
    TB_TASK_KIND_I64_FROM_STRING_ARRAY = 36,
    TB_TASK_KIND_BOOL_FROM_STRING_ARRAY = 37,
    TB_TASK_KIND_I64_FROM_BOOL_ARRAY_ARRAY = 38,
    TB_TASK_KIND_BOOL_FROM_BOOL_ARRAY_ARRAY = 39,
    TB_TASK_KIND_STRING_ARRAY = 40,
    TB_TASK_KIND_STRING_ARRAY_FROM_STRING_ARRAY = 41,
    TB_TASK_KIND_NUM_FROM_INT_ARRAY = 42,
    TB_TASK_KIND_I64_FROM_STRING_ARRAY_ARRAY = 43,
    TB_TASK_KIND_BOOL_FROM_STRING_ARRAY_ARRAY = 44,
    TB_TASK_KIND_STRING_FROM_STRING_ARRAY = 45,
    TB_TASK_KIND_I64_FROM_STRING_INT_ARRAY = 46,
    TB_TASK_KIND_BOOL_FROM_STRING_INT_ARRAY = 47,
    TB_TASK_KIND_STRING_FROM_STRING_INT_ARRAY = 48,
    TB_TASK_KIND_STRING_FROM_STRING_ARRAY_ARRAY = 49,
    TB_TASK_KIND_I64_FROM_STRING_ARRAY_INT_ARRAY = 50,
    TB_TASK_KIND_BOOL_FROM_STRING_ARRAY_INT_ARRAY = 51,
    TB_TASK_KIND_STRING_FROM_STRING_ARRAY_INT_ARRAY = 52,
    TB_TASK_KIND_I64_FROM_GRIDS,
    TB_TASK_KIND_BOOL_FROM_GRIDS,
    TB_TASK_KIND_STRING_FROM_GRIDS,
    TB_TASK_KIND_ARRAY_FROM_GRIDS,
    TB_TASK_KIND_STRING_ARRAY_FROM_GRID,
    TB_TASK_KIND_STRING_ARRAY_FROM_ARRAY_SCALARS,
    TB_TASK_KIND_STRING_ARRAY_FROM_GRID_SCALARS,
    TB_TASK_KIND_BOOL_ARRAY,
    TB_TASK_KIND_BOOL_ARRAY_FROM_ARRAY,
    TB_TASK_KIND_BOOL_ARRAY_FROM_GRID,
    TB_TASK_KIND_BOOL_ARRAY_FROM_GRID_SCALARS,
    TB_TASK_KIND_GRID_FROM_GRID,
    TB_TASK_KIND_GRID_FROM_GRID_SCALARS
} tb_task_kind;

typedef struct tb_task {
    tb_task_kind kind;
    union {
        int64_t i64_arg;
        bool bool_arg;
        char* string_arg;
        tb_num num_arg;
        struct {
            void* numbers;
            void* flags;
            void* words;
        } grids;
    } arg;
    void* secondary_arg;
    void (*release_primary_array)(void*);
    union {
        tb_i64_from_i64_task_fn i64_from_i64_fn;
        tb_i64_from_bool_task_fn i64_from_bool_fn;
        tb_i64_task_fn i64_fn;
        tb_bool_from_i64_task_fn bool_from_i64_fn;
        tb_bool_from_bool_task_fn bool_from_bool_fn;
        tb_bool_task_fn bool_fn;
        tb_string_from_i64_task_fn string_from_i64_fn;
        tb_string_from_bool_task_fn string_from_bool_fn;
        tb_string_task_fn string_fn;
        tb_i64_from_string_task_fn i64_from_string_fn;
        tb_bool_from_string_task_fn bool_from_string_fn;
        tb_bool_from_int_array_task_fn bool_from_int_array_fn;
        tb_bool_from_int_array_array_task_fn bool_from_int_array_array_fn;
        tb_string_from_int_array_task_fn string_from_int_array_fn;
        tb_string_from_int_array_array_task_fn string_from_int_array_array_fn;
        tb_string_from_string_task_fn string_from_string_fn;
        tb_i64_from_string_int_array_task_fn i64_from_string_int_array_fn;
        tb_bool_from_string_int_array_task_fn bool_from_string_int_array_fn;
        tb_string_from_string_int_array_task_fn string_from_string_int_array_fn;
        int64_t (*i64_from_grids_fn)(void*, void*, void*);
        tb_i64_from_string_array_int_array_task_fn i64_from_string_array_int_array_fn;
        bool (*bool_from_grids_fn)(void*, void*, void*);
        tb_bool_from_string_array_int_array_task_fn bool_from_string_array_int_array_fn;
        char* (*string_from_grids_fn)(void*, void*, void*);
        void* (*array_from_grids_fn)(void*, void*, void*);
        tb_string_from_string_array_int_array_task_fn string_from_string_array_int_array_fn;
        tb_i64_from_int_array_task_fn i64_from_int_array_fn;
        tb_i64_from_int_array_array_task_fn i64_from_int_array_array_fn;
        tb_i64_from_bool_array_array_task_fn i64_from_bool_array_array_fn;
        tb_i64_from_bool_array_task_fn i64_from_bool_array_fn;
        tb_bool_from_bool_array_task_fn bool_from_bool_array_fn;
        tb_bool_from_bool_array_array_task_fn bool_from_bool_array_array_fn;
        tb_i64_from_string_array_task_fn i64_from_string_array_fn;
        tb_bool_from_string_array_task_fn bool_from_string_array_fn;
        tb_string_from_string_array_task_fn string_from_string_array_fn;
        tb_i64_from_string_array_array_task_fn i64_from_string_array_array_fn;
        tb_bool_from_string_array_array_task_fn bool_from_string_array_array_fn;
        tb_string_from_string_array_array_task_fn string_from_string_array_array_fn;
        tb_int_array_task_fn int_array_fn;
        tb_int_array_from_i64_task_fn int_array_from_i64_fn;
        tb_int_array_from_bool_task_fn int_array_from_bool_fn;
        tb_int_array_from_string_task_fn int_array_from_string_fn;
        tb_int_array_from_int_array_task_fn int_array_from_int_array_fn;
        tb_int_array_from_int_array_array_task_fn int_array_from_int_array_array_fn;
        tb_int_array_array_task_fn int_array_array_fn;
        tb_int_array_array_from_i64_task_fn int_array_array_from_i64_fn;
        tb_int_array_array_from_bool_task_fn int_array_array_from_bool_fn;
        tb_int_array_array_from_string_task_fn int_array_array_from_string_fn;
        tb_int_array_array_from_int_array_task_fn int_array_array_from_int_array_fn;
        tb_int_array_array_from_int_array_array_task_fn int_array_array_from_int_array_array_fn;
        tb_string_array_task_fn string_array_fn;
        tb_array_from_array_task_fn array_from_array_fn;
        void* (*array_with_scalars_fn)(void*, void*);
        tb_num_task_fn num_fn;
        tb_num_from_num_task_fn num_from_num_fn;
        tb_num_from_i64_task_fn num_from_i64_fn;
        tb_num_from_int_array_task_fn num_from_int_array_fn;
    } function;
    union {
        tb_future_i64* i64_future;
        tb_future_num* num_future;
        tb_future_bool* bool_future;
        tb_future_string* string_future;
        tb_future_int_array* int_array_future;
        tb_future_int_array_array* int_array_array_future;
    } future;
    struct tb_task* next;
} tb_task;

typedef struct tb_thread_pool {
    pthread_mutex_t mutex;
    pthread_cond_t cond;
    int refcount;
    int worker_count;
    bool stop;
    pthread_t* workers;
    tb_task* head;
    tb_task* tail;
} tb_thread_pool;

static bool tb_future_wait_for(pthread_mutex_t* mutex, pthread_cond_t* cond, bool* done, int64_t timeout_ms) {
    if (*done || timeout_ms <= 0) {
        return *done;
    }
    struct timespec deadline;
    if (clock_gettime(CLOCK_REALTIME, &deadline) != 0) {
        return false;
    }
    deadline.tv_sec += timeout_ms / 1000;
    deadline.tv_nsec += (timeout_ms % 1000) * 1000000;
    if (deadline.tv_nsec >= 1000000000) {
        deadline.tv_sec += 1;
        deadline.tv_nsec -= 1000000000;
    }
    while (!*done) {
        int wait_result = pthread_cond_timedwait(cond, mutex, &deadline);
        if (wait_result == ETIMEDOUT) {
            return *done;
        }
        if (wait_result != 0) {
            return false;
        }
    }
    return true;
}

static void tb_future_i64_release_internal(tb_future_i64* future) {
    bool should_free = false;
    char* error = NULL;
    pthread_mutex_lock(&future->mutex);
    future->refcount -= 1;
    should_free = future->refcount == 0;
    error = future->error;
    pthread_mutex_unlock(&future->mutex);
    if (!should_free) {
        return;
    }
    if (error != NULL) {
        tb_runtime_release(error);
    }
    pthread_cond_destroy(&future->cond);
    pthread_mutex_destroy(&future->mutex);
    free(future);
}

static void tb_future_num_release_internal(tb_future_num* future) {
    bool should_free = false;
    char* error = NULL;
    pthread_mutex_lock(&future->mutex);
    future->refcount -= 1;
    should_free = future->refcount == 0;
    error = future->error;
    pthread_mutex_unlock(&future->mutex);
    if (!should_free) {
        return;
    }
    if (error != NULL) {
        tb_runtime_release(error);
    }
    pthread_cond_destroy(&future->cond);
    pthread_mutex_destroy(&future->mutex);
    free(future);
}

static void tb_future_num_complete(tb_future_num* future, tb_num result) {
    pthread_mutex_lock(&future->mutex);
    future->result = result;
    future->failed = false;
    future->done = true;
    pthread_cond_broadcast(&future->cond);
    pthread_mutex_unlock(&future->mutex);
    tb_future_num_release_internal(future);
}

static void tb_future_num_fail(tb_future_num* future, char* error) {
    pthread_mutex_lock(&future->mutex);
    future->failed = true;
    future->error = error;
    future->done = true;
    pthread_cond_broadcast(&future->cond);
    pthread_mutex_unlock(&future->mutex);
    tb_future_num_release_internal(future);
}

static void tb_future_bool_release_internal(tb_future_bool* future) {
    bool should_free = false;
    char* error = NULL;
    pthread_mutex_lock(&future->mutex);
    future->refcount -= 1;
    should_free = future->refcount == 0;
    error = future->error;
    pthread_mutex_unlock(&future->mutex);
    if (!should_free) {
        return;
    }
    if (error != NULL) {
        tb_runtime_release(error);
    }
    pthread_cond_destroy(&future->cond);
    pthread_mutex_destroy(&future->mutex);
    free(future);
}

static void tb_future_string_release_internal(tb_future_string* future) {
    bool should_free = false;
    char* error = NULL;
    char* result = NULL;
    pthread_mutex_lock(&future->mutex);
    future->refcount -= 1;
    should_free = future->refcount == 0;
    error = future->error;
    result = future->result;
    pthread_mutex_unlock(&future->mutex);
    if (!should_free) {
        return;
    }
    if (error != NULL) {
        tb_runtime_release(error);
    }
    if (result != NULL) {
        tb_runtime_release(result);
    }
    pthread_cond_destroy(&future->cond);
    pthread_mutex_destroy(&future->mutex);
    free(future);
}

static void tb_future_int_array_release_internal(tb_future_int_array* future) {
    bool should_free = false;
    char* error = NULL;
    void* result = NULL;
    pthread_mutex_lock(&future->mutex);
    future->refcount -= 1;
    should_free = future->refcount == 0;
    error = future->error;
    result = future->result;
    pthread_mutex_unlock(&future->mutex);
    if (!should_free) {
        return;
    }
    if (error != NULL) {
        tb_runtime_release(error);
    }
    future->release_result(result);
    pthread_cond_destroy(&future->cond);
    pthread_mutex_destroy(&future->mutex);
    free(future);
}

static void tb_future_int_array_complete(tb_future_int_array* future, void* result) {
    pthread_mutex_lock(&future->mutex);
    future->result = result;
    future->failed = false;
    future->done = true;
    pthread_cond_broadcast(&future->cond);
    pthread_mutex_unlock(&future->mutex);
    tb_future_int_array_release_internal(future);
}

static void tb_future_int_array_fail(tb_future_int_array* future, char* error) {
    pthread_mutex_lock(&future->mutex);
    future->failed = true;
    future->error = error;
    future->done = true;
    pthread_cond_broadcast(&future->cond);
    pthread_mutex_unlock(&future->mutex);
    tb_future_int_array_release_internal(future);
}

static void tb_future_unlock_and_rethrow(pthread_mutex_t* mutex, char* error) {
    /* Take the catch's reference before unlocking. Never jump with the lock held. */
    char* message = error == NULL ? NULL : (char*)tb_runtime_retain(error);
    pthread_mutex_unlock(mutex);
    __tb_exception_message = message;
    tb_runtime_longjmp(__tb_exception_handler, 1);
}

static void tb_thread_pool_release_grids(tb_task* task) {
    tb_thread_pool_int_array_array_snapshot_free(task->arg.grids.numbers);
    tb_thread_pool_bool_array_array_snapshot_free(task->arg.grids.flags);
    tb_thread_pool_string_array_array_snapshot_free(task->arg.grids.words);
}

static bool tb_array_worker_has_scalars(tb_task_kind kind) {
    return kind == TB_TASK_KIND_GRID_FROM_GRID_SCALARS ||
           kind == TB_TASK_KIND_BOOL_ARRAY_FROM_GRID_SCALARS ||
           kind == TB_TASK_KIND_STRING_ARRAY_FROM_ARRAY_SCALARS ||
           kind == TB_TASK_KIND_STRING_ARRAY_FROM_GRID_SCALARS;
}

static bool tb_array_worker_has_input(tb_task_kind kind) {
    return kind == TB_TASK_KIND_GRID_FROM_GRID ||
           kind == TB_TASK_KIND_BOOL_ARRAY_FROM_ARRAY ||
           kind == TB_TASK_KIND_BOOL_ARRAY_FROM_GRID ||
           kind == TB_TASK_KIND_STRING_ARRAY_FROM_STRING_ARRAY ||
           kind == TB_TASK_KIND_STRING_ARRAY_FROM_GRID ||
           tb_array_worker_has_scalars(kind);
}

/* A returned row transfers to the future, while the other rows stay with the grid. */
static void tb_detach_result_row(void** rows, unsigned char* owned, int32_t count, void* result) {
    if (!result) {
        return;
    }
    for (int32_t i = 0; i < count; ++i) {
        if (rows[i] == result) {
            owned[i] = 0;
        }
    }
}

/* A named worker may return an input grid or one of its rows. Transfer
   just that object to the future before disposing of the other snapshots. */
static void tb_thread_pool_transfer_grid_result(tb_task* task, void* result) {
    void (*release)(void*) = task->future.int_array_future->release_result;
    tb_thread_pool_int_array_array* numbers = task->arg.grids.numbers;
    tb_thread_pool_bool_array_array* flags = task->arg.grids.flags;
    tb_thread_pool_string_array_array* words = task->arg.grids.words;
    if (result == numbers) {
        task->arg.grids.numbers = NULL;
    } else if (result == flags) {
        task->arg.grids.flags = NULL;
    } else if (result == words) {
        task->arg.grids.words = NULL;
    } else if (release == tb_thread_pool_int_array_snapshot_free && numbers) {
        tb_detach_result_row(numbers->data, numbers->owned, numbers->length, result);
    } else if (release == tb_thread_pool_bool_array_snapshot_free && flags) {
        tb_detach_result_row(flags->data, flags->owned, flags->length, result);
    } else if (release == tb_thread_pool_string_array_snapshot_free && words) {
        tb_detach_result_row(words->data, words->owned, words->length, result);
    }
    tb_thread_pool_release_grids(task);
}

static void tb_array_worker_release_inputs(tb_task* task, void* result) {
    if (tb_array_worker_has_scalars(task->kind)) {
        tb_thread_pool_int_array_snapshot_free(task->secondary_arg);
    }
    void* input = task->arg.string_arg;
    if (task->kind == TB_TASK_KIND_GRID_FROM_GRID || task->kind == TB_TASK_KIND_GRID_FROM_GRID_SCALARS) {
        /* Input and result have the same grid type. An identity return
           transfers the input snapshot to the future. */
        if (input != result) {
            task->future.int_array_future->release_result(input);
        }
        return;
    }
    if (task->kind == TB_TASK_KIND_STRING_ARRAY_FROM_GRID ||
        task->kind == TB_TASK_KIND_STRING_ARRAY_FROM_GRID_SCALARS) {
        tb_thread_pool_string_array_array* grid = input;
        if (grid) {
            tb_detach_result_row(grid->data, grid->owned, grid->length, result);
        }
        tb_thread_pool_string_array_array_snapshot_free(input);
    } else if (task->kind == TB_TASK_KIND_BOOL_ARRAY_FROM_GRID ||
               task->kind == TB_TASK_KIND_BOOL_ARRAY_FROM_GRID_SCALARS) {
        tb_thread_pool_bool_array_array* grid = input;
        if (grid) {
            tb_detach_result_row(grid->data, grid->owned, grid->length, result);
        }
        tb_thread_pool_bool_array_array_snapshot_free(input);
    } else if (result != input) {
        if (task->kind == TB_TASK_KIND_BOOL_ARRAY_FROM_ARRAY) {
            tb_thread_pool_bool_array_snapshot_free(input);
        } else {
            tb_thread_pool_string_array_snapshot_free(input);
        }
    }
}

static void* tb_thread_pool_worker(void* raw_pool) {
    tb_thread_pool* pool = (tb_thread_pool*)raw_pool;
    for (;;) {
        pthread_mutex_lock(&pool->mutex);
        while (pool->head == NULL && !pool->stop) {
            pthread_cond_wait(&pool->cond, &pool->mutex);
        }
        if (pool->head == NULL && pool->stop) {
            pthread_mutex_unlock(&pool->mutex);
            return NULL;
        }
        tb_task* task = pool->head;
        pool->head = task->next;
        if (pool->head == NULL) {
            pool->tail = NULL;
        }
        pthread_mutex_unlock(&pool->mutex);

        void* previous_handler = __tb_exception_handler;
        char* previous_message = __tb_exception_message;
        jmp_buf env;
        int caught = setjmp(env);
        if (caught == 0) {
            __tb_exception_handler = (void*)env;
            __tb_exception_message = NULL;
        }

        if (task->kind == TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_I64 && caught == 0) {
            tb_future_int_array_complete(task->future.int_array_array_future, task->function.int_array_array_from_i64_fn(task->arg.i64_arg));
        } else if (task->kind == TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_BOOL && caught == 0) {
            tb_future_int_array_complete(task->future.int_array_array_future, task->function.int_array_array_from_bool_fn(task->arg.bool_arg));
        } else if (task->kind == TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_STRING && caught == 0) {
            void* result = task->function.int_array_array_from_string_fn(task->arg.string_arg);
            tb_runtime_release(task->arg.string_arg);
            tb_future_int_array_complete(task->future.int_array_array_future, result);
        } else if (task->kind == TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_INT_ARRAY && caught == 0) {
            void* result = task->function.int_array_array_from_int_array_fn(task->arg.string_arg);
            tb_thread_pool_int_array_snapshot_free(task->arg.string_arg);
            tb_future_int_array_complete(task->future.int_array_array_future, result);
        } else if (task->kind == TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_INT_ARRAY_ARRAY && caught == 0) {
            void* result = task->function.int_array_array_from_int_array_array_fn(task->arg.string_arg);
            tb_thread_pool_int_array_array_snapshot_free(task->arg.string_arg);
            tb_future_int_array_complete(task->future.int_array_array_future, result);
        } else if (task->kind == TB_TASK_KIND_INT_ARRAY_ARRAY && caught == 0) {
            tb_future_int_array_complete(task->future.int_array_array_future, task->function.int_array_array_fn());
        } else if ((task->kind == TB_TASK_KIND_INT_ARRAY || task->kind == TB_TASK_KIND_BOOL_ARRAY) && caught == 0) {
            tb_future_int_array_complete(task->future.int_array_future, task->function.int_array_fn());
        } else if (task->kind == TB_TASK_KIND_INT_ARRAY_FROM_I64 && caught == 0) {
            tb_future_int_array_complete(task->future.int_array_future, task->function.int_array_from_i64_fn(task->arg.i64_arg));
        } else if (task->kind == TB_TASK_KIND_INT_ARRAY_FROM_BOOL && caught == 0) {
            tb_future_int_array_complete(task->future.int_array_future, task->function.int_array_from_bool_fn(task->arg.bool_arg));
        } else if (task->kind == TB_TASK_KIND_INT_ARRAY_FROM_STRING && caught == 0) {
            void* result = task->function.int_array_from_string_fn(task->arg.string_arg);
            tb_runtime_release(task->arg.string_arg);
            tb_future_int_array_complete(task->future.int_array_future, result);
        } else if (task->kind == TB_TASK_KIND_INT_ARRAY_FROM_INT_ARRAY && caught == 0) {
            void* result = task->function.int_array_from_int_array_fn(task->arg.string_arg);
            tb_thread_pool_int_array_snapshot_free(task->arg.string_arg);
            tb_future_int_array_complete(task->future.int_array_future, result);
        } else if (task->kind == TB_TASK_KIND_INT_ARRAY_FROM_INT_ARRAY_ARRAY && caught == 0) {
            void* result = task->function.int_array_from_int_array_array_fn(task->arg.string_arg);
            tb_thread_pool_int_array_array_snapshot_free(task->arg.string_arg);
            tb_future_int_array_complete(task->future.int_array_future, result);
        } else if (task->kind == TB_TASK_KIND_I64_FROM_INT_ARRAY_ARRAY && caught == 0) {
            int64_t result = task->function.i64_from_int_array_array_fn(task->arg.string_arg);
            tb_thread_pool_int_array_array_snapshot_free(task->arg.string_arg);
            pthread_mutex_lock(&task->future.i64_future->mutex); task->future.i64_future->result = result; task->future.i64_future->failed = false; task->future.i64_future->done = true; pthread_cond_broadcast(&task->future.i64_future->cond); pthread_mutex_unlock(&task->future.i64_future->mutex); tb_future_i64_release_internal(task->future.i64_future);
        } else if (task->kind == TB_TASK_KIND_I64_FROM_BOOL_ARRAY_ARRAY && caught == 0) {
            int64_t result = task->function.i64_from_bool_array_array_fn(task->arg.string_arg);
            tb_thread_pool_bool_array_array_snapshot_free(task->arg.string_arg);
            pthread_mutex_lock(&task->future.i64_future->mutex); task->future.i64_future->result = result; task->future.i64_future->failed = false; task->future.i64_future->done = true; pthread_cond_broadcast(&task->future.i64_future->cond); pthread_mutex_unlock(&task->future.i64_future->mutex); tb_future_i64_release_internal(task->future.i64_future);
        } else if (task->kind == TB_TASK_KIND_I64_FROM_INT_ARRAY && caught == 0) {
            int64_t result = task->function.i64_from_int_array_fn(task->arg.string_arg);
            tb_thread_pool_int_array_snapshot_free(task->arg.string_arg);
            pthread_mutex_lock(&task->future.i64_future->mutex); task->future.i64_future->result = result; task->future.i64_future->failed = false; task->future.i64_future->done = true; pthread_cond_broadcast(&task->future.i64_future->cond); pthread_mutex_unlock(&task->future.i64_future->mutex); tb_future_i64_release_internal(task->future.i64_future);
        } else if (task->kind == TB_TASK_KIND_I64_FROM_BOOL_ARRAY && caught == 0) {
            int64_t result = task->function.i64_from_bool_array_fn(task->arg.string_arg);
            tb_thread_pool_bool_array_snapshot_free(task->arg.string_arg);
            pthread_mutex_lock(&task->future.i64_future->mutex); task->future.i64_future->result = result; task->future.i64_future->failed = false; task->future.i64_future->done = true; pthread_cond_broadcast(&task->future.i64_future->cond); pthread_mutex_unlock(&task->future.i64_future->mutex); tb_future_i64_release_internal(task->future.i64_future);
        } else if (task->kind == TB_TASK_KIND_I64_FROM_STRING_ARRAY && caught == 0) {
            int64_t result = task->function.i64_from_string_array_fn(task->arg.string_arg);
            tb_thread_pool_string_array_snapshot_free(task->arg.string_arg);
            pthread_mutex_lock(&task->future.i64_future->mutex); task->future.i64_future->result = result; task->future.i64_future->failed = false; task->future.i64_future->done = true; pthread_cond_broadcast(&task->future.i64_future->cond); pthread_mutex_unlock(&task->future.i64_future->mutex); tb_future_i64_release_internal(task->future.i64_future);
        } else if (task->kind == TB_TASK_KIND_I64_FROM_STRING_ARRAY_ARRAY && caught == 0) {
            int64_t result = task->function.i64_from_string_array_array_fn(task->arg.string_arg);
            tb_thread_pool_string_array_array_snapshot_free(task->arg.string_arg);
            pthread_mutex_lock(&task->future.i64_future->mutex); task->future.i64_future->result = result; task->future.i64_future->failed = false; task->future.i64_future->done = true; pthread_cond_broadcast(&task->future.i64_future->cond); pthread_mutex_unlock(&task->future.i64_future->mutex); tb_future_i64_release_internal(task->future.i64_future);
        } else if (task->kind == TB_TASK_KIND_BOOL_FROM_INT_ARRAY && caught == 0) {
            bool result = task->function.bool_from_int_array_fn(task->arg.string_arg);
            tb_thread_pool_int_array_snapshot_free(task->arg.string_arg);
            pthread_mutex_lock(&task->future.bool_future->mutex);
            task->future.bool_future->result = result;
            task->future.bool_future->failed = false;
            task->future.bool_future->done = true;
            pthread_cond_broadcast(&task->future.bool_future->cond);
            pthread_mutex_unlock(&task->future.bool_future->mutex);
            tb_future_bool_release_internal(task->future.bool_future);
        } else if (task->kind == TB_TASK_KIND_BOOL_FROM_INT_ARRAY_ARRAY && caught == 0) {
            bool result = task->function.bool_from_int_array_array_fn(task->arg.string_arg);
            tb_thread_pool_int_array_array_snapshot_free(task->arg.string_arg);
            pthread_mutex_lock(&task->future.bool_future->mutex);
            task->future.bool_future->result = result;
            task->future.bool_future->failed = false;
            task->future.bool_future->done = true;
            pthread_cond_broadcast(&task->future.bool_future->cond);
            pthread_mutex_unlock(&task->future.bool_future->mutex);
            tb_future_bool_release_internal(task->future.bool_future);
        } else if (task->kind == TB_TASK_KIND_BOOL_FROM_BOOL_ARRAY_ARRAY && caught == 0) {
            bool result = task->function.bool_from_bool_array_array_fn(task->arg.string_arg);
            tb_thread_pool_bool_array_array_snapshot_free(task->arg.string_arg);
            pthread_mutex_lock(&task->future.bool_future->mutex);
            task->future.bool_future->result = result;
            task->future.bool_future->failed = false;
            task->future.bool_future->done = true;
            pthread_cond_broadcast(&task->future.bool_future->cond);
            pthread_mutex_unlock(&task->future.bool_future->mutex);
            tb_future_bool_release_internal(task->future.bool_future);
        } else if (task->kind == TB_TASK_KIND_BOOL_FROM_BOOL_ARRAY && caught == 0) {
            bool result = task->function.bool_from_bool_array_fn(task->arg.string_arg);
            tb_thread_pool_bool_array_snapshot_free(task->arg.string_arg);
            pthread_mutex_lock(&task->future.bool_future->mutex);
            task->future.bool_future->result = result;
            task->future.bool_future->failed = false;
            task->future.bool_future->done = true;
            pthread_cond_broadcast(&task->future.bool_future->cond);
            pthread_mutex_unlock(&task->future.bool_future->mutex);
            tb_future_bool_release_internal(task->future.bool_future);
        } else if (task->kind == TB_TASK_KIND_BOOL_FROM_STRING_ARRAY && caught == 0) {
            bool result = task->function.bool_from_string_array_fn(task->arg.string_arg);
            tb_thread_pool_string_array_snapshot_free(task->arg.string_arg);
            pthread_mutex_lock(&task->future.bool_future->mutex);
            task->future.bool_future->result = result;
            task->future.bool_future->failed = false;
            task->future.bool_future->done = true;
            pthread_cond_broadcast(&task->future.bool_future->cond);
            pthread_mutex_unlock(&task->future.bool_future->mutex);
            tb_future_bool_release_internal(task->future.bool_future);
        } else if (task->kind == TB_TASK_KIND_BOOL_FROM_STRING_ARRAY_ARRAY && caught == 0) {
            bool result = task->function.bool_from_string_array_array_fn(task->arg.string_arg);
            tb_thread_pool_string_array_array_snapshot_free(task->arg.string_arg);
            pthread_mutex_lock(&task->future.bool_future->mutex);
            task->future.bool_future->result = result;
            task->future.bool_future->failed = false;
            task->future.bool_future->done = true;
            pthread_cond_broadcast(&task->future.bool_future->cond);
            pthread_mutex_unlock(&task->future.bool_future->mutex);
            tb_future_bool_release_internal(task->future.bool_future);
        } else if (task->kind == TB_TASK_KIND_STRING_FROM_INT_ARRAY && caught == 0) {
            char* result = task->function.string_from_int_array_fn(task->arg.string_arg);
            tb_thread_pool_int_array_snapshot_free(task->arg.string_arg);
            pthread_mutex_lock(&task->future.string_future->mutex);
            task->future.string_future->result = result;
            task->future.string_future->failed = false;
            task->future.string_future->done = true;
            pthread_cond_broadcast(&task->future.string_future->cond);
            pthread_mutex_unlock(&task->future.string_future->mutex);
            tb_future_string_release_internal(task->future.string_future);
        } else if (task->kind == TB_TASK_KIND_STRING_FROM_INT_ARRAY_ARRAY && caught == 0) {
            char* result = task->function.string_from_int_array_array_fn(task->arg.string_arg);
            tb_thread_pool_int_array_array_snapshot_free(task->arg.string_arg);
            pthread_mutex_lock(&task->future.string_future->mutex);
            task->future.string_future->result = result;
            task->future.string_future->failed = false;
            task->future.string_future->done = true;
            pthread_cond_broadcast(&task->future.string_future->cond);
            pthread_mutex_unlock(&task->future.string_future->mutex);
            tb_future_string_release_internal(task->future.string_future);
        } else if (task->kind == TB_TASK_KIND_I64 && caught == 0) {
            int64_t result = task->function.i64_fn();
            pthread_mutex_lock(&task->future.i64_future->mutex);
            task->future.i64_future->result = result;
            task->future.i64_future->failed = false;
            task->future.i64_future->done = true;
            pthread_cond_broadcast(&task->future.i64_future->cond);
            pthread_mutex_unlock(&task->future.i64_future->mutex);
            tb_future_i64_release_internal(task->future.i64_future);
        } else if (task->kind == TB_TASK_KIND_NUM && caught == 0) {
            tb_future_num_complete(task->future.num_future, task->function.num_fn());
        } else if (task->kind == TB_TASK_KIND_NUM_FROM_NUM && caught == 0) {
            tb_future_num_complete(task->future.num_future, task->function.num_from_num_fn(task->arg.num_arg));
        } else if (task->kind == TB_TASK_KIND_NUM_FROM_I64 && caught == 0) {
            tb_future_num_complete(task->future.num_future, task->function.num_from_i64_fn(task->arg.i64_arg));
        } else if (task->kind == TB_TASK_KIND_NUM_FROM_INT_ARRAY && caught == 0) {
            tb_num result = task->function.num_from_int_array_fn(task->arg.string_arg);
            tb_thread_pool_int_array_snapshot_free(task->arg.string_arg);
            tb_future_num_complete(task->future.num_future, result);
        } else if (task->kind == TB_TASK_KIND_BOOL && caught == 0) {
            bool result = task->function.bool_fn();
            pthread_mutex_lock(&task->future.bool_future->mutex);
            task->future.bool_future->result = result;
            task->future.bool_future->failed = false;
            task->future.bool_future->done = true;
            pthread_cond_broadcast(&task->future.bool_future->cond);
            pthread_mutex_unlock(&task->future.bool_future->mutex);
            tb_future_bool_release_internal(task->future.bool_future);
        } else if (task->kind == TB_TASK_KIND_STRING && caught == 0) {
            char* result = task->function.string_fn();
            pthread_mutex_lock(&task->future.string_future->mutex);
            task->future.string_future->result = result;
            task->future.string_future->failed = false;
            task->future.string_future->done = true;
            pthread_cond_broadcast(&task->future.string_future->cond);
            pthread_mutex_unlock(&task->future.string_future->mutex);
            tb_future_string_release_internal(task->future.string_future);
        } else if (task->kind == TB_TASK_KIND_I64_FROM_I64 && caught == 0) {
            int64_t result = task->function.i64_from_i64_fn(task->arg.i64_arg);
            pthread_mutex_lock(&task->future.i64_future->mutex);
            task->future.i64_future->result = result;
            task->future.i64_future->failed = false;
            task->future.i64_future->done = true;
            pthread_cond_broadcast(&task->future.i64_future->cond);
            pthread_mutex_unlock(&task->future.i64_future->mutex);
            tb_future_i64_release_internal(task->future.i64_future);
        } else if (task->kind == TB_TASK_KIND_I64_FROM_BOOL && caught == 0) {
            int64_t result = task->function.i64_from_bool_fn(task->arg.bool_arg);
            pthread_mutex_lock(&task->future.i64_future->mutex);
            task->future.i64_future->result = result;
            task->future.i64_future->failed = false;
            task->future.i64_future->done = true;
            pthread_cond_broadcast(&task->future.i64_future->cond);
            pthread_mutex_unlock(&task->future.i64_future->mutex);
            tb_future_i64_release_internal(task->future.i64_future);
        } else if (task->kind == TB_TASK_KIND_BOOL_FROM_I64 && caught == 0) {
            bool result = task->function.bool_from_i64_fn(task->arg.i64_arg);
            pthread_mutex_lock(&task->future.bool_future->mutex);
            task->future.bool_future->result = result;
            task->future.bool_future->failed = false;
            task->future.bool_future->done = true;
            pthread_cond_broadcast(&task->future.bool_future->cond);
            pthread_mutex_unlock(&task->future.bool_future->mutex);
            tb_future_bool_release_internal(task->future.bool_future);
        } else if (task->kind == TB_TASK_KIND_BOOL_FROM_BOOL && caught == 0) {
            bool result = task->function.bool_from_bool_fn(task->arg.bool_arg);
            pthread_mutex_lock(&task->future.bool_future->mutex);
            task->future.bool_future->result = result;
            task->future.bool_future->failed = false;
            task->future.bool_future->done = true;
            pthread_cond_broadcast(&task->future.bool_future->cond);
            pthread_mutex_unlock(&task->future.bool_future->mutex);
            tb_future_bool_release_internal(task->future.bool_future);
        } else if (task->kind == TB_TASK_KIND_STRING_FROM_I64 && caught == 0) {
            char* result = task->function.string_from_i64_fn(task->arg.i64_arg);
            pthread_mutex_lock(&task->future.string_future->mutex);
            task->future.string_future->result = result;
            task->future.string_future->failed = false;
            task->future.string_future->done = true;
            pthread_cond_broadcast(&task->future.string_future->cond);
            pthread_mutex_unlock(&task->future.string_future->mutex);
            tb_future_string_release_internal(task->future.string_future);
        } else if (task->kind == TB_TASK_KIND_STRING_FROM_BOOL && caught == 0) {
            char* result = task->function.string_from_bool_fn(task->arg.bool_arg);
            pthread_mutex_lock(&task->future.string_future->mutex);
            task->future.string_future->result = result;
            task->future.string_future->failed = false;
            task->future.string_future->done = true;
            pthread_cond_broadcast(&task->future.string_future->cond);
            pthread_mutex_unlock(&task->future.string_future->mutex);
            tb_future_string_release_internal(task->future.string_future);
        } else if (task->kind == TB_TASK_KIND_I64_FROM_STRING && caught == 0) {
            int64_t result = task->function.i64_from_string_fn(task->arg.string_arg);
            tb_runtime_release(task->arg.string_arg);
            pthread_mutex_lock(&task->future.i64_future->mutex);
            task->future.i64_future->result = result;
            task->future.i64_future->failed = false;
            task->future.i64_future->done = true;
            pthread_cond_broadcast(&task->future.i64_future->cond);
            pthread_mutex_unlock(&task->future.i64_future->mutex);
            tb_future_i64_release_internal(task->future.i64_future);
        } else if (task->kind == TB_TASK_KIND_BOOL_FROM_STRING && caught == 0) {
            bool result = task->function.bool_from_string_fn(task->arg.string_arg);
            tb_runtime_release(task->arg.string_arg);
            pthread_mutex_lock(&task->future.bool_future->mutex);
            task->future.bool_future->result = result;
            task->future.bool_future->failed = false;
            task->future.bool_future->done = true;
            pthread_cond_broadcast(&task->future.bool_future->cond);
            pthread_mutex_unlock(&task->future.bool_future->mutex);
            tb_future_bool_release_internal(task->future.bool_future);
        } else if (task->kind == TB_TASK_KIND_STRING_FROM_STRING && caught == 0) {
            char* result = task->function.string_from_string_fn(task->arg.string_arg);
            tb_runtime_release(task->arg.string_arg);
            pthread_mutex_lock(&task->future.string_future->mutex);
            task->future.string_future->result = result;
            task->future.string_future->failed = false;
            task->future.string_future->done = true;
            pthread_cond_broadcast(&task->future.string_future->cond);
            pthread_mutex_unlock(&task->future.string_future->mutex);
            tb_future_string_release_internal(task->future.string_future);
        } else if (task->kind == TB_TASK_KIND_STRING_FROM_STRING_ARRAY && caught == 0) {
            char* result = task->function.string_from_string_array_fn(task->arg.string_arg);
            tb_thread_pool_string_array_snapshot_free(task->arg.string_arg);
            pthread_mutex_lock(&task->future.string_future->mutex);
            task->future.string_future->result = result;
            task->future.string_future->failed = false;
            task->future.string_future->done = true;
            pthread_cond_broadcast(&task->future.string_future->cond);
            pthread_mutex_unlock(&task->future.string_future->mutex);
            tb_future_string_release_internal(task->future.string_future);
        } else if (task->kind == TB_TASK_KIND_STRING_FROM_STRING_ARRAY_ARRAY && caught == 0) {
            char* result = task->function.string_from_string_array_array_fn(task->arg.string_arg);
            tb_thread_pool_string_array_array_snapshot_free(task->arg.string_arg);
            pthread_mutex_lock(&task->future.string_future->mutex);
            task->future.string_future->result = result;
            task->future.string_future->failed = false;
            task->future.string_future->done = true;
            pthread_cond_broadcast(&task->future.string_future->cond);
            pthread_mutex_unlock(&task->future.string_future->mutex);
            tb_future_string_release_internal(task->future.string_future);
        } else if (task->kind == TB_TASK_KIND_I64_FROM_STRING_INT_ARRAY && caught == 0) {
            int64_t result = task->function.i64_from_string_int_array_fn(task->arg.string_arg, task->secondary_arg);
            tb_runtime_release(task->arg.string_arg);
            tb_thread_pool_int_array_snapshot_free(task->secondary_arg);
            pthread_mutex_lock(&task->future.i64_future->mutex);
            task->future.i64_future->result = result;
            task->future.i64_future->failed = false;
            task->future.i64_future->done = true;
            pthread_cond_broadcast(&task->future.i64_future->cond);
            pthread_mutex_unlock(&task->future.i64_future->mutex);
            tb_future_i64_release_internal(task->future.i64_future);
        } else if (task->kind == TB_TASK_KIND_BOOL_FROM_STRING_INT_ARRAY && caught == 0) {
            bool result = task->function.bool_from_string_int_array_fn(task->arg.string_arg, task->secondary_arg);
            tb_runtime_release(task->arg.string_arg);
            tb_thread_pool_int_array_snapshot_free(task->secondary_arg);
            pthread_mutex_lock(&task->future.bool_future->mutex);
            task->future.bool_future->result = result;
            task->future.bool_future->failed = false;
            task->future.bool_future->done = true;
            pthread_cond_broadcast(&task->future.bool_future->cond);
            pthread_mutex_unlock(&task->future.bool_future->mutex);
            tb_future_bool_release_internal(task->future.bool_future);
        } else if (task->kind == TB_TASK_KIND_STRING_FROM_STRING_INT_ARRAY && caught == 0) {
            char* result = task->function.string_from_string_int_array_fn(task->arg.string_arg, task->secondary_arg);
            tb_runtime_release(task->arg.string_arg);
            tb_thread_pool_int_array_snapshot_free(task->secondary_arg);
            pthread_mutex_lock(&task->future.string_future->mutex);
            task->future.string_future->result = result;
            task->future.string_future->failed = false;
            task->future.string_future->done = true;
            pthread_cond_broadcast(&task->future.string_future->cond);
            pthread_mutex_unlock(&task->future.string_future->mutex);
            tb_future_string_release_internal(task->future.string_future);
        } else if ((task->kind == TB_TASK_KIND_I64_FROM_STRING_ARRAY_INT_ARRAY || task->kind == TB_TASK_KIND_I64_FROM_GRIDS) && caught == 0) {
            int64_t result;
            if (task->kind == TB_TASK_KIND_I64_FROM_GRIDS) {
                result = task->function.i64_from_grids_fn(task->arg.grids.numbers, task->arg.grids.flags, task->arg.grids.words);
                tb_thread_pool_release_grids(task);
            } else {
                result = task->function.i64_from_string_array_int_array_fn(task->arg.string_arg, task->secondary_arg);
                task->release_primary_array(task->arg.string_arg);
                tb_thread_pool_int_array_snapshot_free(task->secondary_arg);
            }
            pthread_mutex_lock(&task->future.i64_future->mutex);
            task->future.i64_future->result = result;
            task->future.i64_future->failed = false;
            task->future.i64_future->done = true;
            pthread_cond_broadcast(&task->future.i64_future->cond);
            pthread_mutex_unlock(&task->future.i64_future->mutex);
            tb_future_i64_release_internal(task->future.i64_future);
        } else if ((task->kind == TB_TASK_KIND_BOOL_FROM_STRING_ARRAY_INT_ARRAY || task->kind == TB_TASK_KIND_BOOL_FROM_GRIDS) && caught == 0) {
            bool result;
            if (task->kind == TB_TASK_KIND_BOOL_FROM_GRIDS) {
                result = task->function.bool_from_grids_fn(task->arg.grids.numbers, task->arg.grids.flags, task->arg.grids.words);
                tb_thread_pool_release_grids(task);
            } else {
                result = task->function.bool_from_string_array_int_array_fn(task->arg.string_arg, task->secondary_arg);
                task->release_primary_array(task->arg.string_arg);
                tb_thread_pool_int_array_snapshot_free(task->secondary_arg);
            }
            pthread_mutex_lock(&task->future.bool_future->mutex);
            task->future.bool_future->result = result;
            task->future.bool_future->failed = false;
            task->future.bool_future->done = true;
            pthread_cond_broadcast(&task->future.bool_future->cond);
            pthread_mutex_unlock(&task->future.bool_future->mutex);
            tb_future_bool_release_internal(task->future.bool_future);
        } else if ((task->kind == TB_TASK_KIND_STRING_FROM_STRING_ARRAY_INT_ARRAY || task->kind == TB_TASK_KIND_STRING_FROM_GRIDS) && caught == 0) {
            char* result;
            if (task->kind == TB_TASK_KIND_STRING_FROM_GRIDS) {
                result = task->function.string_from_grids_fn(task->arg.grids.numbers, task->arg.grids.flags, task->arg.grids.words);
                tb_thread_pool_release_grids(task);
            } else {
                result = task->function.string_from_string_array_int_array_fn(task->arg.string_arg, task->secondary_arg);
                task->release_primary_array(task->arg.string_arg);
                tb_thread_pool_int_array_snapshot_free(task->secondary_arg);
            }
            pthread_mutex_lock(&task->future.string_future->mutex);
            task->future.string_future->result = result;
            task->future.string_future->failed = false;
            task->future.string_future->done = true;
            pthread_cond_broadcast(&task->future.string_future->cond);
            pthread_mutex_unlock(&task->future.string_future->mutex);
            tb_future_string_release_internal(task->future.string_future);
        } else if (task->kind == TB_TASK_KIND_ARRAY_FROM_GRIDS && caught == 0) {
            void* result = task->function.array_from_grids_fn(task->arg.grids.numbers, task->arg.grids.flags, task->arg.grids.words);
            tb_thread_pool_transfer_grid_result(task, result);
            tb_future_int_array_complete(task->future.int_array_future, result);
        } else if (task->kind == TB_TASK_KIND_STRING_ARRAY && caught == 0) {
            tb_future_int_array_complete(task->future.int_array_future, task->function.string_array_fn());
        } else if (tb_array_worker_has_input(task->kind) && caught == 0) {
            void* input = task->arg.string_arg;
            void* result = tb_array_worker_has_scalars(task->kind)
                ? task->function.array_with_scalars_fn(input, task->secondary_arg)
                : task->function.array_from_array_fn(input);
            tb_array_worker_release_inputs(task, result);
            tb_future_int_array_complete(task->future.int_array_future, result);
        } else if (caught != 0) {
            /* The throw transfers an owned message; task argument cleanup is independent. */
            char* error = __tb_exception_message;
            __tb_exception_message = NULL;
            if (task->kind == TB_TASK_KIND_ARRAY_FROM_GRIDS) {
                tb_thread_pool_release_grids(task);
                tb_future_int_array_fail(task->future.int_array_future, error);
            } else if (task->kind == TB_TASK_KIND_STRING_ARRAY || tb_array_worker_has_input(task->kind)) {
                if (tb_array_worker_has_input(task->kind)) {
                    tb_array_worker_release_inputs(task, NULL);
                }
                tb_future_int_array_fail(task->future.int_array_future, error);
            } else if (task->kind == TB_TASK_KIND_INT_ARRAY_ARRAY || task->kind == TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_I64 || task->kind == TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_BOOL || task->kind == TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_STRING || task->kind == TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_INT_ARRAY || task->kind == TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_INT_ARRAY_ARRAY) {
                if (task->kind == TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_STRING) {
                    tb_runtime_release(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_INT_ARRAY) {
                    tb_thread_pool_int_array_snapshot_free(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_INT_ARRAY_ARRAY) {
                    tb_thread_pool_int_array_array_snapshot_free(task->arg.string_arg);
                }
                tb_future_int_array_fail(task->future.int_array_array_future, error);
            } else if (task->kind == TB_TASK_KIND_BOOL_ARRAY || task->kind == TB_TASK_KIND_INT_ARRAY || task->kind == TB_TASK_KIND_INT_ARRAY_FROM_I64 || task->kind == TB_TASK_KIND_INT_ARRAY_FROM_BOOL || task->kind == TB_TASK_KIND_INT_ARRAY_FROM_STRING || task->kind == TB_TASK_KIND_INT_ARRAY_FROM_INT_ARRAY || task->kind == TB_TASK_KIND_INT_ARRAY_FROM_INT_ARRAY_ARRAY) {
                if (task->kind == TB_TASK_KIND_INT_ARRAY_FROM_STRING) {
                    tb_runtime_release(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_INT_ARRAY_FROM_INT_ARRAY) {
                    tb_thread_pool_int_array_snapshot_free(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_INT_ARRAY_FROM_INT_ARRAY_ARRAY) {
                    tb_thread_pool_int_array_array_snapshot_free(task->arg.string_arg);
                }
                tb_future_int_array_fail(task->future.int_array_future, error);
            } else if (task->kind == TB_TASK_KIND_NUM || task->kind == TB_TASK_KIND_NUM_FROM_NUM || task->kind == TB_TASK_KIND_NUM_FROM_I64 || task->kind == TB_TASK_KIND_NUM_FROM_INT_ARRAY) {
                if (task->kind == TB_TASK_KIND_NUM_FROM_INT_ARRAY) {
                    tb_thread_pool_int_array_snapshot_free(task->arg.string_arg);
                }
                tb_future_num_fail(task->future.num_future, error);
            } else if (task->kind == TB_TASK_KIND_I64 || task->kind == TB_TASK_KIND_I64_FROM_I64 || task->kind == TB_TASK_KIND_I64_FROM_BOOL || task->kind == TB_TASK_KIND_I64_FROM_STRING || task->kind == TB_TASK_KIND_I64_FROM_INT_ARRAY || task->kind == TB_TASK_KIND_I64_FROM_INT_ARRAY_ARRAY || task->kind == TB_TASK_KIND_I64_FROM_BOOL_ARRAY || task->kind == TB_TASK_KIND_I64_FROM_STRING_ARRAY || task->kind == TB_TASK_KIND_I64_FROM_BOOL_ARRAY_ARRAY || task->kind == TB_TASK_KIND_I64_FROM_STRING_ARRAY_ARRAY || task->kind == TB_TASK_KIND_I64_FROM_STRING_INT_ARRAY || task->kind == TB_TASK_KIND_I64_FROM_STRING_ARRAY_INT_ARRAY || task->kind == TB_TASK_KIND_I64_FROM_GRIDS) {
                if (task->kind == TB_TASK_KIND_I64_FROM_STRING) {
                    tb_runtime_release(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_I64_FROM_STRING_INT_ARRAY) {
                    tb_runtime_release(task->arg.string_arg);
                    tb_thread_pool_int_array_snapshot_free(task->secondary_arg);
                }
                if (task->kind == TB_TASK_KIND_I64_FROM_GRIDS) {
                    tb_thread_pool_release_grids(task);
                }
                if (task->kind == TB_TASK_KIND_I64_FROM_STRING_ARRAY_INT_ARRAY) {
                    task->release_primary_array(task->arg.string_arg);
                    tb_thread_pool_int_array_snapshot_free(task->secondary_arg);
                }
                if (task->kind == TB_TASK_KIND_I64_FROM_INT_ARRAY) {
                    tb_thread_pool_int_array_snapshot_free(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_I64_FROM_INT_ARRAY_ARRAY) {
                    tb_thread_pool_int_array_array_snapshot_free(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_I64_FROM_BOOL_ARRAY) {
                    tb_thread_pool_bool_array_snapshot_free(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_I64_FROM_STRING_ARRAY) {
                    tb_thread_pool_string_array_snapshot_free(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_I64_FROM_BOOL_ARRAY_ARRAY) {
                    tb_thread_pool_bool_array_array_snapshot_free(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_I64_FROM_STRING_ARRAY_ARRAY) {
                    tb_thread_pool_string_array_array_snapshot_free(task->arg.string_arg);
                }
                pthread_mutex_lock(&task->future.i64_future->mutex);
                task->future.i64_future->failed = true;
                task->future.i64_future->error = error;
                task->future.i64_future->done = true;
                pthread_cond_broadcast(&task->future.i64_future->cond);
                pthread_mutex_unlock(&task->future.i64_future->mutex);
                tb_future_i64_release_internal(task->future.i64_future);
            } else if (task->kind == TB_TASK_KIND_BOOL || task->kind == TB_TASK_KIND_BOOL_FROM_I64 || task->kind == TB_TASK_KIND_BOOL_FROM_BOOL || task->kind == TB_TASK_KIND_BOOL_FROM_STRING || task->kind == TB_TASK_KIND_BOOL_FROM_INT_ARRAY || task->kind == TB_TASK_KIND_BOOL_FROM_INT_ARRAY_ARRAY || task->kind == TB_TASK_KIND_BOOL_FROM_BOOL_ARRAY || task->kind == TB_TASK_KIND_BOOL_FROM_STRING_ARRAY || task->kind == TB_TASK_KIND_BOOL_FROM_BOOL_ARRAY_ARRAY || task->kind == TB_TASK_KIND_BOOL_FROM_STRING_ARRAY_ARRAY || task->kind == TB_TASK_KIND_BOOL_FROM_STRING_INT_ARRAY || task->kind == TB_TASK_KIND_BOOL_FROM_STRING_ARRAY_INT_ARRAY || task->kind == TB_TASK_KIND_BOOL_FROM_GRIDS) {
                if (task->kind == TB_TASK_KIND_BOOL_FROM_STRING) {
                    tb_runtime_release(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_BOOL_FROM_STRING_INT_ARRAY) {
                    tb_runtime_release(task->arg.string_arg);
                    tb_thread_pool_int_array_snapshot_free(task->secondary_arg);
                }
                if (task->kind == TB_TASK_KIND_BOOL_FROM_GRIDS) {
                    tb_thread_pool_release_grids(task);
                }
                if (task->kind == TB_TASK_KIND_BOOL_FROM_STRING_ARRAY_INT_ARRAY) {
                    task->release_primary_array(task->arg.string_arg);
                    tb_thread_pool_int_array_snapshot_free(task->secondary_arg);
                }
                if (task->kind == TB_TASK_KIND_BOOL_FROM_INT_ARRAY) {
                    tb_thread_pool_int_array_snapshot_free(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_BOOL_FROM_INT_ARRAY_ARRAY) {
                    tb_thread_pool_int_array_array_snapshot_free(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_BOOL_FROM_BOOL_ARRAY) {
                    tb_thread_pool_bool_array_snapshot_free(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_BOOL_FROM_STRING_ARRAY) {
                    tb_thread_pool_string_array_snapshot_free(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_BOOL_FROM_BOOL_ARRAY_ARRAY) {
                    tb_thread_pool_bool_array_array_snapshot_free(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_BOOL_FROM_STRING_ARRAY_ARRAY) {
                    tb_thread_pool_string_array_array_snapshot_free(task->arg.string_arg);
                }
                pthread_mutex_lock(&task->future.bool_future->mutex);
                task->future.bool_future->failed = true;
                task->future.bool_future->error = error;
                task->future.bool_future->done = true;
                pthread_cond_broadcast(&task->future.bool_future->cond);
                pthread_mutex_unlock(&task->future.bool_future->mutex);
                tb_future_bool_release_internal(task->future.bool_future);
            } else {
                if (task->kind == TB_TASK_KIND_STRING_FROM_INT_ARRAY) {
                    tb_thread_pool_int_array_snapshot_free(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_STRING_FROM_INT_ARRAY_ARRAY) {
                    tb_thread_pool_int_array_array_snapshot_free(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_STRING_FROM_STRING) {
                    tb_runtime_release(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_STRING_FROM_STRING_ARRAY) {
                    tb_thread_pool_string_array_snapshot_free(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_STRING_FROM_STRING_ARRAY_ARRAY) {
                    tb_thread_pool_string_array_array_snapshot_free(task->arg.string_arg);
                }
                if (task->kind == TB_TASK_KIND_STRING_FROM_STRING_INT_ARRAY) {
                    tb_runtime_release(task->arg.string_arg);
                    tb_thread_pool_int_array_snapshot_free(task->secondary_arg);
                }
                if (task->kind == TB_TASK_KIND_STRING_FROM_GRIDS) {
                    tb_thread_pool_release_grids(task);
                }
                if (task->kind == TB_TASK_KIND_STRING_FROM_STRING_ARRAY_INT_ARRAY) {
                    task->release_primary_array(task->arg.string_arg);
                    tb_thread_pool_int_array_snapshot_free(task->secondary_arg);
                }
                pthread_mutex_lock(&task->future.string_future->mutex);
                task->future.string_future->failed = true;
                task->future.string_future->error = error;
                task->future.string_future->done = true;
                pthread_cond_broadcast(&task->future.string_future->cond);
                pthread_mutex_unlock(&task->future.string_future->mutex);
                tb_future_string_release_internal(task->future.string_future);
            }
        }
#ifdef TB_RUNTIME_TRACE
        /* A failed task can jump over the generated function epilogue. */
        extern _Thread_local int32_t __tb_trace_depth;
        __tb_trace_depth = 0;
#endif
        __tb_exception_handler = previous_handler;
        __tb_exception_message = previous_message;
        free(task);
    }
}

tb_thread_pool* tb_thread_pool_new(int64_t thread_count) {
    if (thread_count < 1 || thread_count > INT_MAX) {
        fputs("thread_pool requires a thread count from 1 to 2147483647\n", stderr);
        exit(1);
    }
    bool mutex_initialized = false;
    bool cond_initialized = false;
    int started_workers = 0;
    tb_thread_pool* pool = (tb_thread_pool*)malloc(sizeof(tb_thread_pool));
    if (pool == NULL) {
        goto startup_failed;
    }
    pool->workers = NULL;
    if (!tb_thread_pool_size_fits((uint64_t)thread_count, sizeof(*pool->workers))) {
        goto startup_failed;
    }
    pool->workers = (pthread_t*)malloc(sizeof(*pool->workers) * (size_t)thread_count);
    if (pool->workers == NULL) {
        goto startup_failed;
    }
    if (pthread_mutex_init(&pool->mutex, NULL) != 0) {
        goto startup_failed;
    }
    mutex_initialized = true;
    if (pthread_cond_init(&pool->cond, NULL) != 0) {
        goto startup_failed;
    }
    cond_initialized = true;
    pool->refcount = 1;
    pool->worker_count = (int)thread_count;
    pool->stop = false;
    pool->head = NULL;
    pool->tail = NULL;
    for (int index = 0; index < pool->worker_count; index += 1) {
        if (pthread_create(&pool->workers[index], NULL, tb_thread_pool_worker, pool) != 0) {
            goto startup_failed;
        }
        started_workers += 1;
    }
    return pool;

startup_failed:
    if (started_workers > 0) {
        pthread_mutex_lock(&pool->mutex);
        pool->stop = true;
        pthread_cond_broadcast(&pool->cond);
        pthread_mutex_unlock(&pool->mutex);
        for (int index = 0; index < started_workers; index += 1) {
            pthread_join(pool->workers[index], NULL);
        }
    }
    if (cond_initialized) {
        pthread_cond_destroy(&pool->cond);
    }
    if (mutex_initialized) {
        pthread_mutex_destroy(&pool->mutex);
    }
    if (pool != NULL) {
        free(pool->workers);
        free(pool);
    }
    fputs("thread_pool startup failed\n", stderr);
    exit(1);
}

tb_thread_pool* tb_thread_pool_retain(tb_thread_pool* pool) {
    if (pool == NULL) {
        return NULL;
    }
    pthread_mutex_lock(&pool->mutex);
    pool->refcount += 1;
    pthread_mutex_unlock(&pool->mutex);
    return pool;
}

tb_future_i64* tb_thread_pool_submit_i64(tb_thread_pool* pool, tb_i64_task_fn function) {
    tb_future_i64* future = (tb_future_i64*)tb_thread_pool_checked_malloc(sizeof(tb_future_i64));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = 0;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_I64;
    task->function.i64_fn = function;
    task->future.i64_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_num* tb_thread_pool_submit_num(tb_thread_pool* pool, tb_num_task_fn function) {
    tb_future_num* future = (tb_future_num*)tb_thread_pool_checked_malloc(sizeof(tb_future_num));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = (tb_num){0, 0};

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_NUM;
    task->function.num_fn = function;
    task->future.num_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_num* tb_thread_pool_submit_num_num(tb_thread_pool* pool, tb_num_from_num_task_fn function, tb_num arg) {
    tb_future_num* future = (tb_future_num*)tb_thread_pool_checked_malloc(sizeof(tb_future_num));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = (tb_num){0, 0};

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_NUM_FROM_NUM;
    task->arg.num_arg = arg;
    task->function.num_from_num_fn = function;
    task->future.num_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_num* tb_thread_pool_submit_num_i64(tb_thread_pool* pool, tb_num_from_i64_task_fn function, int64_t arg) {
    tb_future_num* future = (tb_future_num*)tb_thread_pool_checked_malloc(sizeof(tb_future_num));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = (tb_num){0, 0};

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_NUM_FROM_I64;
    task->arg.i64_arg = arg;
    task->function.num_from_i64_fn = function;
    task->future.num_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_num* tb_thread_pool_submit_num_int_array(tb_thread_pool* pool, tb_num_from_int_array_task_fn function, void* arg) {
    tb_future_num* future = (tb_future_num*)tb_thread_pool_checked_malloc(sizeof(tb_future_num));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = (tb_num){0, 0};

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_NUM_FROM_INT_ARRAY;
    task->arg.string_arg = tb_thread_pool_int_array_snapshot(arg);
    task->function.num_from_int_array_fn = function;
    task->future.num_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_bool* tb_thread_pool_submit_bool(tb_thread_pool* pool, tb_bool_task_fn function) {
    tb_future_bool* future = (tb_future_bool*)tb_thread_pool_checked_malloc(sizeof(tb_future_bool));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = false;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_BOOL;
    task->function.bool_fn = function;
    task->future.bool_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_string* tb_thread_pool_submit_string(tb_thread_pool* pool, tb_string_task_fn function) {
    tb_future_string* future = (tb_future_string*)tb_thread_pool_checked_malloc(sizeof(tb_future_string));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = NULL;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_STRING;
    task->function.string_fn = function;
    task->future.string_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

void tb_thread_pool_release(tb_thread_pool* pool) {
    bool should_destroy = false;
    if (pool == NULL) {
        return;
    }
    pthread_mutex_lock(&pool->mutex);
    pool->refcount -= 1;
    should_destroy = pool->refcount == 0;
    if (should_destroy) {
        pool->stop = true;
        pthread_cond_broadcast(&pool->cond);
    }
    pthread_mutex_unlock(&pool->mutex);
    if (!should_destroy) {
        return;
    }
    for (int index = 0; index < pool->worker_count; index += 1) {
        pthread_join(pool->workers[index], NULL);
    }
    pthread_cond_destroy(&pool->cond);
    pthread_mutex_destroy(&pool->mutex);
    free(pool->workers);
    free(pool);
}

static tb_future_int_array* tb_future_int_array_new(void (*release_result)(void*)) {
    tb_future_int_array* future = (tb_future_int_array*)tb_thread_pool_checked_malloc(sizeof(tb_future_int_array));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = NULL;
    future->release_result = release_result;
    return future;
}

static void tb_thread_pool_enqueue(tb_thread_pool* pool, tb_task* task) {
    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
}

tb_future_int_array* tb_thread_pool_submit_int_array(tb_thread_pool* pool, tb_int_array_task_fn function) {
    tb_future_int_array* future = tb_future_int_array_new(tb_thread_pool_int_array_snapshot_free);
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_INT_ARRAY;
    task->function.int_array_fn = function;
    task->future.int_array_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_int_array* tb_thread_pool_submit_int_array_i64(tb_thread_pool* pool, tb_int_array_from_i64_task_fn function, int64_t arg) {
    tb_future_int_array* future = tb_future_int_array_new(tb_thread_pool_int_array_snapshot_free);
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_INT_ARRAY_FROM_I64;
    task->arg.i64_arg = arg;
    task->function.int_array_from_i64_fn = function;
    task->future.int_array_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_int_array* tb_thread_pool_submit_int_array_bool(tb_thread_pool* pool, tb_int_array_from_bool_task_fn function, bool arg) {
    tb_future_int_array* future = tb_future_int_array_new(tb_thread_pool_int_array_snapshot_free);
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_INT_ARRAY_FROM_BOOL;
    task->arg.bool_arg = arg;
    task->function.int_array_from_bool_fn = function;
    task->future.int_array_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_int_array* tb_thread_pool_submit_int_array_string(tb_thread_pool* pool, tb_int_array_from_string_task_fn function, char* arg) {
    tb_future_int_array* future = tb_future_int_array_new(tb_thread_pool_int_array_snapshot_free);
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_INT_ARRAY_FROM_STRING;
    task->arg.string_arg = (char*)tb_runtime_retain(arg);
    task->function.int_array_from_string_fn = function;
    task->future.int_array_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_int_array* tb_thread_pool_submit_int_array_int_array(tb_thread_pool* pool, tb_int_array_from_int_array_task_fn function, void* arg) {
    tb_future_int_array* future = tb_future_int_array_new(tb_thread_pool_int_array_snapshot_free);
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_INT_ARRAY_FROM_INT_ARRAY;
    task->arg.string_arg = tb_thread_pool_int_array_snapshot(arg);
    task->function.int_array_from_int_array_fn = function;
    task->future.int_array_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_int_array* tb_thread_pool_submit_int_array_int_array_array(tb_thread_pool* pool, tb_int_array_from_int_array_array_task_fn function, void* arg) {
    tb_future_int_array* future = tb_future_int_array_new(tb_thread_pool_int_array_snapshot_free);
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_INT_ARRAY_FROM_INT_ARRAY_ARRAY;
    task->arg.string_arg = tb_thread_pool_int_array_array_snapshot(arg);
    task->function.int_array_from_int_array_array_fn = function;
    task->future.int_array_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_int_array_array* tb_thread_pool_submit_int_array_array(tb_thread_pool* pool, tb_int_array_array_task_fn function) {
    tb_future_int_array_array* future = tb_future_int_array_new(tb_thread_pool_int_array_array_snapshot_free);
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_INT_ARRAY_ARRAY;
    task->function.int_array_array_fn = function;
    task->future.int_array_array_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_int_array_array* tb_thread_pool_submit_int_array_array_i64(tb_thread_pool* pool, tb_int_array_array_from_i64_task_fn function, int64_t arg) {
    tb_future_int_array_array* future = tb_future_int_array_new(tb_thread_pool_int_array_array_snapshot_free);
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_I64;
    task->arg.i64_arg = arg;
    task->function.int_array_array_from_i64_fn = function;
    task->future.int_array_array_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_int_array_array* tb_thread_pool_submit_int_array_array_bool(tb_thread_pool* pool, tb_int_array_array_from_bool_task_fn function, bool arg) {
    tb_future_int_array_array* future = tb_future_int_array_new(tb_thread_pool_int_array_array_snapshot_free);
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_BOOL;
    task->arg.bool_arg = arg;
    task->function.int_array_array_from_bool_fn = function;
    task->future.int_array_array_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_int_array_array* tb_thread_pool_submit_int_array_array_string(tb_thread_pool* pool, tb_int_array_array_from_string_task_fn function, char* arg) {
    tb_future_int_array_array* future = tb_future_int_array_new(tb_thread_pool_int_array_array_snapshot_free);
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_STRING;
    task->arg.string_arg = (char*)tb_runtime_retain(arg);
    task->function.int_array_array_from_string_fn = function;
    task->future.int_array_array_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_int_array_array* tb_thread_pool_submit_int_array_array_int_array(tb_thread_pool* pool, tb_int_array_array_from_int_array_task_fn function, void* arg) {
    tb_future_int_array_array* future = tb_future_int_array_new(tb_thread_pool_int_array_array_snapshot_free);
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_INT_ARRAY;
    task->arg.string_arg = tb_thread_pool_int_array_snapshot(arg);
    task->function.int_array_array_from_int_array_fn = function;
    task->future.int_array_array_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_int_array_array* tb_thread_pool_submit_int_array_array_int_array_array(tb_thread_pool* pool, tb_int_array_array_from_int_array_array_task_fn function, void* arg) {
    tb_future_int_array_array* future = tb_future_int_array_new(tb_thread_pool_int_array_array_snapshot_free);
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_INT_ARRAY_ARRAY_FROM_INT_ARRAY_ARRAY;
    task->arg.string_arg = tb_thread_pool_int_array_array_snapshot(arg);
    task->function.int_array_array_from_int_array_array_fn = function;
    task->future.int_array_array_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_string_array* tb_thread_pool_submit_string_array(tb_thread_pool* pool, tb_string_array_task_fn function) {
    tb_future_string_array* future = tb_future_int_array_new(tb_thread_pool_string_array_snapshot_free);
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_STRING_ARRAY;
    task->function.string_array_fn = function;
    task->future.int_array_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

static tb_task* tb_array_worker_task(tb_task_kind kind, void* snapshot, void (*release_result)(void*)) {
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = kind;
    task->arg.string_arg = snapshot;
    task->future.int_array_future = tb_future_int_array_new(release_result);
    task->next = NULL;
    return task;
}

static tb_future_int_array* tb_enqueue_array_worker(tb_thread_pool* pool, tb_task* task) {
    tb_future_int_array* future = task->future.int_array_future;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_int_array* tb_thread_pool_submit_bool_grid(tb_thread_pool* pool, tb_int_array_task_fn function) {
    tb_task* task = tb_array_worker_task(TB_TASK_KIND_INT_ARRAY, NULL, tb_thread_pool_bool_array_array_snapshot_free);
    task->function.int_array_fn = function;
    return tb_enqueue_array_worker(pool, task);
}

tb_future_int_array* tb_thread_pool_submit_bool_grid_input(tb_thread_pool* pool, tb_array_from_array_task_fn function, void* arg) {
    void* snapshot = tb_thread_pool_bool_array_array_snapshot(arg);
    tb_task* task = tb_array_worker_task(TB_TASK_KIND_GRID_FROM_GRID, snapshot, tb_thread_pool_bool_array_array_snapshot_free);
    task->function.array_from_array_fn = function;
    return tb_enqueue_array_worker(pool, task);
}

tb_future_int_array* tb_thread_pool_submit_bool_grid_scalars(tb_thread_pool* pool, void* (*function)(void*, void*), void* arg, void* scalars) {
    void* snapshot = tb_thread_pool_bool_array_array_snapshot(arg);
    tb_task* task = tb_array_worker_task(TB_TASK_KIND_GRID_FROM_GRID_SCALARS, snapshot, tb_thread_pool_bool_array_array_snapshot_free);
    task->function.array_with_scalars_fn = function;
    task->secondary_arg = tb_thread_pool_int_array_snapshot(scalars);
    return tb_enqueue_array_worker(pool, task);
}

tb_future_int_array* tb_thread_pool_submit_string_grid(tb_thread_pool* pool, tb_int_array_task_fn function) {
    tb_task* task = tb_array_worker_task(TB_TASK_KIND_INT_ARRAY, NULL, tb_thread_pool_string_array_array_snapshot_free);
    task->function.int_array_fn = function;
    return tb_enqueue_array_worker(pool, task);
}

tb_future_int_array* tb_thread_pool_submit_string_grid_input(tb_thread_pool* pool, tb_array_from_array_task_fn function, void* arg) {
    void* snapshot = tb_thread_pool_string_array_array_snapshot(arg);
    tb_task* task = tb_array_worker_task(TB_TASK_KIND_GRID_FROM_GRID, snapshot, tb_thread_pool_string_array_array_snapshot_free);
    task->function.array_from_array_fn = function;
    return tb_enqueue_array_worker(pool, task);
}

tb_future_int_array* tb_thread_pool_submit_string_grid_scalars(tb_thread_pool* pool, void* (*function)(void*, void*), void* arg, void* scalars) {
    void* snapshot = tb_thread_pool_string_array_array_snapshot(arg);
    tb_task* task = tb_array_worker_task(TB_TASK_KIND_GRID_FROM_GRID_SCALARS, snapshot, tb_thread_pool_string_array_array_snapshot_free);
    task->function.array_with_scalars_fn = function;
    task->secondary_arg = tb_thread_pool_int_array_snapshot(scalars);
    return tb_enqueue_array_worker(pool, task);
}

tb_future_int_array* tb_thread_pool_submit_bool_array(tb_thread_pool* pool, tb_int_array_task_fn function) {
    tb_task* task = tb_array_worker_task(TB_TASK_KIND_BOOL_ARRAY, NULL, tb_thread_pool_bool_array_snapshot_free);
    task->function.int_array_fn = function;
    return tb_enqueue_array_worker(pool, task);
}

tb_future_int_array* tb_thread_pool_submit_bool_array_bool_array(tb_thread_pool* pool, tb_array_from_array_task_fn function, void* arg) {
    tb_task* task = tb_array_worker_task(TB_TASK_KIND_BOOL_ARRAY_FROM_ARRAY, tb_thread_pool_bool_array_snapshot(arg), tb_thread_pool_bool_array_snapshot_free);
    task->function.array_from_array_fn = function;
    return tb_enqueue_array_worker(pool, task);
}

tb_future_int_array* tb_thread_pool_submit_bool_array_bool_array_array(tb_thread_pool* pool, tb_array_from_array_task_fn function, void* arg) {
    tb_task* task = tb_array_worker_task(TB_TASK_KIND_BOOL_ARRAY_FROM_GRID, tb_thread_pool_bool_array_array_snapshot(arg), tb_thread_pool_bool_array_snapshot_free);
    task->function.array_from_array_fn = function;
    return tb_enqueue_array_worker(pool, task);
}

tb_future_int_array* tb_thread_pool_submit_bool_array_bool_array_array_int_array(tb_thread_pool* pool, void* (*function)(void*, void*), void* arg, void* scalars) {
    tb_task* task = tb_array_worker_task(TB_TASK_KIND_BOOL_ARRAY_FROM_GRID_SCALARS, tb_thread_pool_bool_array_array_snapshot(arg), tb_thread_pool_bool_array_snapshot_free);
    task->function.array_with_scalars_fn = function;
    task->secondary_arg = tb_thread_pool_int_array_snapshot(scalars);
    return tb_enqueue_array_worker(pool, task);
}

tb_future_string_array* tb_thread_pool_submit_string_array_string_array(tb_thread_pool* pool, tb_array_from_array_task_fn function, void* arg) {
    tb_task* task = tb_array_worker_task(TB_TASK_KIND_STRING_ARRAY_FROM_STRING_ARRAY, tb_thread_pool_string_array_snapshot(arg), tb_thread_pool_string_array_snapshot_free);
    task->function.array_from_array_fn = function;
    return tb_enqueue_array_worker(pool, task);
}

tb_future_string_array* tb_thread_pool_submit_string_array_string_array_array(tb_thread_pool* pool, tb_array_from_array_task_fn function, void* arg) {
    tb_task* task = tb_array_worker_task(TB_TASK_KIND_STRING_ARRAY_FROM_GRID, tb_thread_pool_string_array_array_snapshot(arg), tb_thread_pool_string_array_snapshot_free);
    task->function.array_from_array_fn = function;
    return tb_enqueue_array_worker(pool, task);
}

tb_future_string_array* tb_thread_pool_submit_string_array_string_array_int_array(tb_thread_pool* pool, void* (*function)(void*, void*), void* arg, void* scalars) {
    tb_task* task = tb_array_worker_task(TB_TASK_KIND_STRING_ARRAY_FROM_ARRAY_SCALARS, tb_thread_pool_string_array_snapshot(arg), tb_thread_pool_string_array_snapshot_free);
    task->function.array_with_scalars_fn = function;
    task->secondary_arg = tb_thread_pool_int_array_snapshot(scalars);
    return tb_enqueue_array_worker(pool, task);
}

tb_future_string_array* tb_thread_pool_submit_string_array_string_array_array_int_array(tb_thread_pool* pool, void* (*function)(void*, void*), void* arg, void* scalars) {
    tb_task* task = tb_array_worker_task(TB_TASK_KIND_STRING_ARRAY_FROM_GRID_SCALARS, tb_thread_pool_string_array_array_snapshot(arg), tb_thread_pool_string_array_snapshot_free);
    task->function.array_with_scalars_fn = function;
    task->secondary_arg = tb_thread_pool_int_array_snapshot(scalars);
    return tb_enqueue_array_worker(pool, task);
}

tb_future_i64* tb_thread_pool_submit_i64_int_array(tb_thread_pool* pool, tb_i64_from_int_array_task_fn function, void* arg) {
    tb_future_i64* future = (tb_future_i64*)tb_thread_pool_checked_malloc(sizeof(tb_future_i64));
    pthread_mutex_init(&future->mutex, NULL); pthread_cond_init(&future->cond, NULL);
    future->refcount = 2; future->done = false; future->failed = false; future->error = NULL; future->result = 0;
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_I64_FROM_INT_ARRAY; task->arg.string_arg = tb_thread_pool_int_array_snapshot(arg); task->function.i64_from_int_array_fn = function; task->future.i64_future = future; task->next = NULL;
    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) { pool->head = task; pool->tail = task; } else { pool->tail->next = task; pool->tail = task; }
    pthread_cond_signal(&pool->cond); pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_i64* tb_thread_pool_submit_i64_int_array_array(tb_thread_pool* pool, tb_i64_from_int_array_array_task_fn function, void* arg) {
    tb_future_i64* future = (tb_future_i64*)tb_thread_pool_checked_malloc(sizeof(tb_future_i64));
    pthread_mutex_init(&future->mutex, NULL); pthread_cond_init(&future->cond, NULL);
    future->refcount = 2; future->done = false; future->failed = false; future->error = NULL; future->result = 0;
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_I64_FROM_INT_ARRAY_ARRAY; task->arg.string_arg = tb_thread_pool_int_array_array_snapshot(arg); task->function.i64_from_int_array_array_fn = function; task->future.i64_future = future; task->next = NULL;
    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) { pool->head = task; pool->tail = task; } else { pool->tail->next = task; pool->tail = task; }
    pthread_cond_signal(&pool->cond); pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_i64* tb_thread_pool_submit_i64_bool_array_array(tb_thread_pool* pool, tb_i64_from_bool_array_array_task_fn function, void* arg) {
    tb_future_i64* future = (tb_future_i64*)tb_thread_pool_checked_malloc(sizeof(tb_future_i64));
    pthread_mutex_init(&future->mutex, NULL); pthread_cond_init(&future->cond, NULL);
    future->refcount = 2; future->done = false; future->failed = false; future->error = NULL; future->result = 0;
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_I64_FROM_BOOL_ARRAY_ARRAY; task->arg.string_arg = tb_thread_pool_bool_array_array_snapshot(arg); task->function.i64_from_bool_array_array_fn = function; task->future.i64_future = future; task->next = NULL;
    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) { pool->head = task; pool->tail = task; } else { pool->tail->next = task; pool->tail = task; }
    pthread_cond_signal(&pool->cond); pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_i64* tb_thread_pool_submit_i64_bool_array(tb_thread_pool* pool, tb_i64_from_bool_array_task_fn function, void* arg) {
    tb_future_i64* future = (tb_future_i64*)tb_thread_pool_checked_malloc(sizeof(tb_future_i64));
    pthread_mutex_init(&future->mutex, NULL); pthread_cond_init(&future->cond, NULL);
    future->refcount = 2; future->done = false; future->failed = false; future->error = NULL; future->result = 0;
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_I64_FROM_BOOL_ARRAY;
    task->arg.string_arg = tb_thread_pool_bool_array_snapshot(arg);
    task->function.i64_from_bool_array_fn = function;
    task->future.i64_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_i64* tb_thread_pool_submit_i64_string_array(tb_thread_pool* pool, tb_i64_from_string_array_task_fn function, void* arg) {
    tb_future_i64* future = (tb_future_i64*)tb_thread_pool_checked_malloc(sizeof(tb_future_i64));
    pthread_mutex_init(&future->mutex, NULL); pthread_cond_init(&future->cond, NULL);
    future->refcount = 2; future->done = false; future->failed = false; future->error = NULL; future->result = 0;
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_I64_FROM_STRING_ARRAY;
    task->arg.string_arg = tb_thread_pool_string_array_snapshot(arg);
    task->function.i64_from_string_array_fn = function;
    task->future.i64_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_i64* tb_thread_pool_submit_i64_string_array_array(tb_thread_pool* pool, tb_i64_from_string_array_array_task_fn function, void* arg) {
    tb_future_i64* future = (tb_future_i64*)tb_thread_pool_checked_malloc(sizeof(tb_future_i64));
    pthread_mutex_init(&future->mutex, NULL); pthread_cond_init(&future->cond, NULL);
    future->refcount = 2; future->done = false; future->failed = false; future->error = NULL; future->result = 0;
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_I64_FROM_STRING_ARRAY_ARRAY;
    task->arg.string_arg = tb_thread_pool_string_array_array_snapshot(arg);
    task->function.i64_from_string_array_array_fn = function;
    task->future.i64_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_i64* tb_thread_pool_submit_i64_i64(tb_thread_pool* pool, tb_i64_from_i64_task_fn function, int64_t arg) {
    tb_future_i64* future = (tb_future_i64*)tb_thread_pool_checked_malloc(sizeof(tb_future_i64));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = 0;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_I64_FROM_I64;
    task->arg.i64_arg = arg;
    task->function.i64_from_i64_fn = function;
    task->future.i64_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_i64* tb_thread_pool_submit_i64_bool(tb_thread_pool* pool, tb_i64_from_bool_task_fn function, bool arg) {
    tb_future_i64* future = (tb_future_i64*)tb_thread_pool_checked_malloc(sizeof(tb_future_i64));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = 0;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_I64_FROM_BOOL;
    task->arg.bool_arg = arg;
    task->function.i64_from_bool_fn = function;
    task->future.i64_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_bool* tb_thread_pool_submit_bool_i64(tb_thread_pool* pool, tb_bool_from_i64_task_fn function, int64_t arg) {
    tb_future_bool* future = (tb_future_bool*)tb_thread_pool_checked_malloc(sizeof(tb_future_bool));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = false;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_BOOL_FROM_I64;
    task->arg.i64_arg = arg;
    task->function.bool_from_i64_fn = function;
    task->future.bool_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_bool* tb_thread_pool_submit_bool_bool(tb_thread_pool* pool, tb_bool_from_bool_task_fn function, bool arg) {
    tb_future_bool* future = (tb_future_bool*)tb_thread_pool_checked_malloc(sizeof(tb_future_bool));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = false;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_BOOL_FROM_BOOL;
    task->arg.bool_arg = arg;
    task->function.bool_from_bool_fn = function;
    task->future.bool_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_string* tb_thread_pool_submit_string_i64(tb_thread_pool* pool, tb_string_from_i64_task_fn function, int64_t arg) {
    tb_future_string* future = (tb_future_string*)tb_thread_pool_checked_malloc(sizeof(tb_future_string));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = NULL;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_STRING_FROM_I64;
    task->arg.i64_arg = arg;
    task->function.string_from_i64_fn = function;
    task->future.string_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_string* tb_thread_pool_submit_string_bool(tb_thread_pool* pool, tb_string_from_bool_task_fn function, bool arg) {
    tb_future_string* future = (tb_future_string*)tb_thread_pool_checked_malloc(sizeof(tb_future_string));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = NULL;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_STRING_FROM_BOOL;
    task->arg.bool_arg = arg;
    task->function.string_from_bool_fn = function;
    task->future.string_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_i64* tb_thread_pool_submit_i64_string(tb_thread_pool* pool, tb_i64_from_string_task_fn function, char* arg) {
    tb_future_i64* future = (tb_future_i64*)tb_thread_pool_checked_malloc(sizeof(tb_future_i64));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = 0;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_I64_FROM_STRING;
    task->arg.string_arg = (char*)tb_runtime_retain(arg);
    task->function.i64_from_string_fn = function;
    task->future.i64_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_bool* tb_thread_pool_submit_bool_string(tb_thread_pool* pool, tb_bool_from_string_task_fn function, char* arg) {
    tb_future_bool* future = (tb_future_bool*)tb_thread_pool_checked_malloc(sizeof(tb_future_bool));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = false;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_BOOL_FROM_STRING;
    task->arg.string_arg = (char*)tb_runtime_retain(arg);
    task->function.bool_from_string_fn = function;
    task->future.bool_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_bool* tb_thread_pool_submit_bool_int_array(tb_thread_pool* pool, tb_bool_from_int_array_task_fn function, void* arg) {
    tb_future_bool* future = (tb_future_bool*)tb_thread_pool_checked_malloc(sizeof(tb_future_bool));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = false;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_BOOL_FROM_INT_ARRAY;
    task->arg.string_arg = tb_thread_pool_int_array_snapshot(arg);
    task->function.bool_from_int_array_fn = function;
    task->future.bool_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_bool* tb_thread_pool_submit_bool_bool_array(tb_thread_pool* pool, tb_bool_from_bool_array_task_fn function, void* arg) {
    tb_future_bool* future = (tb_future_bool*)tb_thread_pool_checked_malloc(sizeof(tb_future_bool));
    pthread_mutex_init(&future->mutex, NULL); pthread_cond_init(&future->cond, NULL);
    future->refcount = 2; future->done = false; future->failed = false; future->error = NULL; future->result = false;
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_BOOL_FROM_BOOL_ARRAY;
    task->arg.string_arg = tb_thread_pool_bool_array_snapshot(arg);
    task->function.bool_from_bool_array_fn = function;
    task->future.bool_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_bool* tb_thread_pool_submit_bool_string_array(tb_thread_pool* pool, tb_bool_from_string_array_task_fn function, void* arg) {
    tb_future_bool* future = (tb_future_bool*)tb_thread_pool_checked_malloc(sizeof(tb_future_bool));
    pthread_mutex_init(&future->mutex, NULL); pthread_cond_init(&future->cond, NULL);
    future->refcount = 2; future->done = false; future->failed = false; future->error = NULL; future->result = false;
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_BOOL_FROM_STRING_ARRAY;
    task->arg.string_arg = tb_thread_pool_string_array_snapshot(arg);
    task->function.bool_from_string_array_fn = function;
    task->future.bool_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_bool* tb_thread_pool_submit_bool_string_array_array(tb_thread_pool* pool, tb_bool_from_string_array_array_task_fn function, void* arg) {
    tb_future_bool* future = (tb_future_bool*)tb_thread_pool_checked_malloc(sizeof(tb_future_bool));
    pthread_mutex_init(&future->mutex, NULL); pthread_cond_init(&future->cond, NULL);
    future->refcount = 2; future->done = false; future->failed = false; future->error = NULL; future->result = false;
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_BOOL_FROM_STRING_ARRAY_ARRAY;
    task->arg.string_arg = tb_thread_pool_string_array_array_snapshot(arg);
    task->function.bool_from_string_array_array_fn = function;
    task->future.bool_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_bool* tb_thread_pool_submit_bool_int_array_array(tb_thread_pool* pool, tb_bool_from_int_array_array_task_fn function, void* arg) {
    tb_future_bool* future = (tb_future_bool*)tb_thread_pool_checked_malloc(sizeof(tb_future_bool));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = false;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_BOOL_FROM_INT_ARRAY_ARRAY;
    task->arg.string_arg = tb_thread_pool_int_array_array_snapshot(arg);
    task->function.bool_from_int_array_array_fn = function;
    task->future.bool_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_bool* tb_thread_pool_submit_bool_bool_array_array(tb_thread_pool* pool, tb_bool_from_bool_array_array_task_fn function, void* arg) {
    tb_future_bool* future = (tb_future_bool*)tb_thread_pool_checked_malloc(sizeof(tb_future_bool));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = false;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_BOOL_FROM_BOOL_ARRAY_ARRAY;
    task->arg.string_arg = tb_thread_pool_bool_array_array_snapshot(arg);
    task->function.bool_from_bool_array_array_fn = function;
    task->future.bool_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_string* tb_thread_pool_submit_string_int_array(tb_thread_pool* pool, tb_string_from_int_array_task_fn function, void* arg) {
    tb_future_string* future = (tb_future_string*)tb_thread_pool_checked_malloc(sizeof(tb_future_string));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = NULL;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_STRING_FROM_INT_ARRAY;
    task->arg.string_arg = tb_thread_pool_int_array_snapshot(arg);
    task->function.string_from_int_array_fn = function;
    task->future.string_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_string* tb_thread_pool_submit_string_int_array_array(tb_thread_pool* pool, tb_string_from_int_array_array_task_fn function, void* arg) {
    tb_future_string* future = (tb_future_string*)tb_thread_pool_checked_malloc(sizeof(tb_future_string));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = NULL;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_STRING_FROM_INT_ARRAY_ARRAY;
    task->arg.string_arg = tb_thread_pool_int_array_array_snapshot(arg);
    task->function.string_from_int_array_array_fn = function;
    task->future.string_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_string* tb_thread_pool_submit_string_string(tb_thread_pool* pool, tb_string_from_string_task_fn function, char* arg) {
    tb_future_string* future = (tb_future_string*)tb_thread_pool_checked_malloc(sizeof(tb_future_string));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = NULL;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_STRING_FROM_STRING;
    task->arg.string_arg = (char*)tb_runtime_retain(arg);
    task->function.string_from_string_fn = function;
    task->future.string_future = future;
    task->next = NULL;

    pthread_mutex_lock(&pool->mutex);
    if (pool->tail == NULL) {
        pool->head = task;
        pool->tail = task;
    } else {
        pool->tail->next = task;
        pool->tail = task;
    }
    pthread_cond_signal(&pool->cond);
    pthread_mutex_unlock(&pool->mutex);
    return future;
}

tb_future_i64* tb_thread_pool_submit_i64_string_int_array(tb_thread_pool* pool, tb_i64_from_string_int_array_task_fn function, char* string_arg, void* scalar_arg) {
    tb_future_i64* future = (tb_future_i64*)tb_thread_pool_checked_malloc(sizeof(tb_future_i64));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = 0;
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_I64_FROM_STRING_INT_ARRAY;
    task->arg.string_arg = (char*)tb_runtime_retain(string_arg);
    task->secondary_arg = tb_thread_pool_int_array_snapshot(scalar_arg);
    task->function.i64_from_string_int_array_fn = function;
    task->future.i64_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_bool* tb_thread_pool_submit_bool_string_int_array(tb_thread_pool* pool, tb_bool_from_string_int_array_task_fn function, char* string_arg, void* scalar_arg) {
    tb_future_bool* future = (tb_future_bool*)tb_thread_pool_checked_malloc(sizeof(tb_future_bool));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = false;
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_BOOL_FROM_STRING_INT_ARRAY;
    task->arg.string_arg = (char*)tb_runtime_retain(string_arg);
    task->secondary_arg = tb_thread_pool_int_array_snapshot(scalar_arg);
    task->function.bool_from_string_int_array_fn = function;
    task->future.bool_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_string* tb_thread_pool_submit_string_string_int_array(tb_thread_pool* pool, tb_string_from_string_int_array_task_fn function, char* string_arg, void* scalar_arg) {
    tb_future_string* future = (tb_future_string*)tb_thread_pool_checked_malloc(sizeof(tb_future_string));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = NULL;
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_STRING_FROM_STRING_INT_ARRAY;
    task->arg.string_arg = (char*)tb_runtime_retain(string_arg);
    task->secondary_arg = tb_thread_pool_int_array_snapshot(scalar_arg);
    task->function.string_from_string_int_array_fn = function;
    task->future.string_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

static tb_task* tb_thread_pool_grid_task(tb_task_kind kind, void* numbers, void* flags, void* words) {
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = kind;
    task->arg.grids.numbers = tb_thread_pool_int_array_array_snapshot(numbers);
    task->arg.grids.flags = tb_thread_pool_bool_array_array_snapshot(flags);
    task->arg.grids.words = tb_thread_pool_string_array_array_snapshot(words);
    task->next = NULL;
    return task;
}

tb_future_int_array* tb_thread_pool_submit_array_grids(
    tb_thread_pool* pool, void* (*function)(void*, void*, void*),
    void* numbers, void* flags, void* words, void (*release_result)(void*)) {
    tb_task* task = tb_thread_pool_grid_task(TB_TASK_KIND_ARRAY_FROM_GRIDS, numbers, flags, words);
    task->function.array_from_grids_fn = function;
    task->future.int_array_future = tb_future_int_array_new(release_result);
    return tb_enqueue_array_worker(pool, task);
}

static tb_future_i64* tb_thread_pool_new_i64_future(void) {
    tb_future_i64* future = (tb_future_i64*)tb_thread_pool_checked_malloc(sizeof(tb_future_i64));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = 0;
    return future;
}

tb_future_i64* tb_thread_pool_submit_i64_grids(tb_thread_pool* pool, int64_t (*function)(void*, void*, void*), void* numbers, void* flags, void* words) {
    tb_future_i64* future = tb_thread_pool_new_i64_future();
    tb_task* task = tb_thread_pool_grid_task(TB_TASK_KIND_I64_FROM_GRIDS, numbers, flags, words);
    task->function.i64_from_grids_fn = function;
    task->future.i64_future = future;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

static tb_future_i64* tb_thread_pool_submit_i64_array_scalars(tb_thread_pool* pool, tb_i64_from_string_array_int_array_task_fn function, void* snapshot, void* scalar_arg, void (*release_primary_array)(void*)) {
    tb_future_i64* future = tb_thread_pool_new_i64_future();
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_I64_FROM_STRING_ARRAY_INT_ARRAY;
    task->arg.string_arg = snapshot;
    task->release_primary_array = release_primary_array;
    task->secondary_arg = tb_thread_pool_int_array_snapshot(scalar_arg);
    task->function.i64_from_string_array_int_array_fn = function;
    task->future.i64_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_i64* tb_thread_pool_submit_i64_string_array_int_array(tb_thread_pool* pool, tb_i64_from_string_array_int_array_task_fn function, void* input, void* scalar_arg) {
    return tb_thread_pool_submit_i64_array_scalars(pool, function, tb_thread_pool_string_array_snapshot(input), scalar_arg,
        tb_thread_pool_string_array_snapshot_free);
}

tb_future_i64* tb_thread_pool_submit_i64_string_array_array_int_array(tb_thread_pool* pool, tb_i64_from_string_array_int_array_task_fn function, void* input, void* scalar_arg) {
    return tb_thread_pool_submit_i64_array_scalars(pool, function, tb_thread_pool_string_array_array_snapshot(input), scalar_arg,
        tb_thread_pool_string_array_array_snapshot_free);
}

tb_future_i64* tb_thread_pool_submit_i64_bool_array_array_int_array(tb_thread_pool* pool, tb_i64_from_string_array_int_array_task_fn function, void* input, void* scalar_arg) {
    return tb_thread_pool_submit_i64_array_scalars(pool, function, tb_thread_pool_bool_array_array_snapshot(input), scalar_arg,
        tb_thread_pool_bool_array_array_snapshot_free);
}

static tb_future_bool* tb_thread_pool_new_bool_future(void) {
    tb_future_bool* future = (tb_future_bool*)tb_thread_pool_checked_malloc(sizeof(tb_future_bool));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = false;
    return future;
}

tb_future_bool* tb_thread_pool_submit_bool_grids(tb_thread_pool* pool, bool (*function)(void*, void*, void*), void* numbers, void* flags, void* words) {
    tb_future_bool* future = tb_thread_pool_new_bool_future();
    tb_task* task = tb_thread_pool_grid_task(TB_TASK_KIND_BOOL_FROM_GRIDS, numbers, flags, words);
    task->function.bool_from_grids_fn = function;
    task->future.bool_future = future;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

static tb_future_bool* tb_thread_pool_submit_bool_array_scalars(tb_thread_pool* pool, tb_bool_from_string_array_int_array_task_fn function, void* snapshot, void* scalar_arg, void (*release_primary_array)(void*)) {
    tb_future_bool* future = tb_thread_pool_new_bool_future();
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_BOOL_FROM_STRING_ARRAY_INT_ARRAY;
    task->arg.string_arg = snapshot;
    task->release_primary_array = release_primary_array;
    task->secondary_arg = tb_thread_pool_int_array_snapshot(scalar_arg);
    task->function.bool_from_string_array_int_array_fn = function;
    task->future.bool_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_bool* tb_thread_pool_submit_bool_string_array_int_array(tb_thread_pool* pool, tb_bool_from_string_array_int_array_task_fn function, void* input, void* scalar_arg) {
    return tb_thread_pool_submit_bool_array_scalars(pool, function, tb_thread_pool_string_array_snapshot(input), scalar_arg,
        tb_thread_pool_string_array_snapshot_free);
}

tb_future_bool* tb_thread_pool_submit_bool_string_array_array_int_array(tb_thread_pool* pool, tb_bool_from_string_array_int_array_task_fn function, void* input, void* scalar_arg) {
    return tb_thread_pool_submit_bool_array_scalars(pool, function, tb_thread_pool_string_array_array_snapshot(input), scalar_arg,
        tb_thread_pool_string_array_array_snapshot_free);
}

tb_future_bool* tb_thread_pool_submit_bool_bool_array_array_int_array(tb_thread_pool* pool, tb_bool_from_string_array_int_array_task_fn function, void* input, void* scalar_arg) {
    return tb_thread_pool_submit_bool_array_scalars(pool, function, tb_thread_pool_bool_array_array_snapshot(input), scalar_arg,
        tb_thread_pool_bool_array_array_snapshot_free);
}

static tb_future_string* tb_thread_pool_new_string_future(void) {
    tb_future_string* future = (tb_future_string*)tb_thread_pool_checked_malloc(sizeof(tb_future_string));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = NULL;
    return future;
}

tb_future_string* tb_thread_pool_submit_string_grids(tb_thread_pool* pool, char* (*function)(void*, void*, void*), void* numbers, void* flags, void* words) {
    tb_future_string* future = tb_thread_pool_new_string_future();
    tb_task* task = tb_thread_pool_grid_task(TB_TASK_KIND_STRING_FROM_GRIDS, numbers, flags, words);
    task->function.string_from_grids_fn = function;
    task->future.string_future = future;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

static tb_future_string* tb_thread_pool_submit_string_array_scalars(tb_thread_pool* pool, tb_string_from_string_array_int_array_task_fn function, void* snapshot, void* scalar_arg, void (*release_primary_array)(void*)) {
    tb_future_string* future = tb_thread_pool_new_string_future();
    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_STRING_FROM_STRING_ARRAY_INT_ARRAY;
    task->arg.string_arg = snapshot;
    task->release_primary_array = release_primary_array;
    task->secondary_arg = tb_thread_pool_int_array_snapshot(scalar_arg);
    task->function.string_from_string_array_int_array_fn = function;
    task->future.string_future = future;
    task->next = NULL;
    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_string* tb_thread_pool_submit_string_string_array_int_array(tb_thread_pool* pool, tb_string_from_string_array_int_array_task_fn function, void* input, void* scalar_arg) {
    return tb_thread_pool_submit_string_array_scalars(pool, function, tb_thread_pool_string_array_snapshot(input), scalar_arg,
        tb_thread_pool_string_array_snapshot_free);
}

tb_future_string* tb_thread_pool_submit_string_string_array_array_int_array(tb_thread_pool* pool, tb_string_from_string_array_int_array_task_fn function, void* input, void* scalar_arg) {
    return tb_thread_pool_submit_string_array_scalars(pool, function, tb_thread_pool_string_array_array_snapshot(input), scalar_arg,
        tb_thread_pool_string_array_array_snapshot_free);
}

tb_future_string* tb_thread_pool_submit_string_string_array(tb_thread_pool* pool, tb_string_from_string_array_task_fn function, void* arg) {
    tb_future_string* future = (tb_future_string*)tb_thread_pool_checked_malloc(sizeof(tb_future_string));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = NULL;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_STRING_FROM_STRING_ARRAY;
    task->arg.string_arg = tb_thread_pool_string_array_snapshot(arg);
    task->function.string_from_string_array_fn = function;
    task->future.string_future = future;
    task->next = NULL;

    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_string* tb_thread_pool_submit_string_string_array_array(tb_thread_pool* pool, tb_string_from_string_array_array_task_fn function, void* arg) {
    tb_future_string* future = (tb_future_string*)tb_thread_pool_checked_malloc(sizeof(tb_future_string));
    pthread_mutex_init(&future->mutex, NULL);
    pthread_cond_init(&future->cond, NULL);
    future->refcount = 2;
    future->done = false;
    future->failed = false;
    future->error = NULL;
    future->result = NULL;

    tb_task* task = (tb_task*)tb_thread_pool_checked_malloc(sizeof(tb_task));
    task->kind = TB_TASK_KIND_STRING_FROM_STRING_ARRAY_ARRAY;
    task->arg.string_arg = tb_thread_pool_string_array_array_snapshot(arg);
    task->function.string_from_string_array_array_fn = function;
    task->future.string_future = future;
    task->next = NULL;

    tb_thread_pool_enqueue(pool, task);
    return future;
}

tb_future_i64* tb_future_i64_retain(tb_future_i64* future) {
    if (future == NULL) {
        return NULL;
    }
    pthread_mutex_lock(&future->mutex);
    future->refcount += 1;
    pthread_mutex_unlock(&future->mutex);
    return future;
}

void tb_future_i64_release(tb_future_i64* future) {
    if (future == NULL) {
        return;
    }
    tb_future_i64_release_internal(future);
}

int64_t tb_future_i64_await(tb_future_i64* future) {
    int64_t result = 0;
    pthread_mutex_lock(&future->mutex);
    while (!future->done) {
        pthread_cond_wait(&future->cond, &future->mutex);
    }
    if (future->failed) {
        tb_future_unlock_and_rethrow(&future->mutex, future->error);
        return result;
    }
    result = future->result;
    pthread_mutex_unlock(&future->mutex);
    return result;
}

tb_future_num* tb_future_num_retain(tb_future_num* future) {
    if (future == NULL) {
        return NULL;
    }
    pthread_mutex_lock(&future->mutex);
    future->refcount += 1;
    pthread_mutex_unlock(&future->mutex);
    return future;
}

void tb_future_num_release(tb_future_num* future) {
    if (future == NULL) {
        return;
    }
    tb_future_num_release_internal(future);
}

tb_num tb_future_num_await(tb_future_num* future) {
    tb_num result = {0, 0};
    pthread_mutex_lock(&future->mutex);
    while (!future->done) {
        pthread_cond_wait(&future->cond, &future->mutex);
    }
    if (future->failed) {
        tb_future_unlock_and_rethrow(&future->mutex, future->error);
        return result;
    }
    result = future->result;
    pthread_mutex_unlock(&future->mutex);
    return result;
}

bool tb_future_num_is_done(tb_future_num* future) {
    bool done = false;
    pthread_mutex_lock(&future->mutex);
    done = future->done;
    pthread_mutex_unlock(&future->mutex);
    return done;
}

bool tb_future_num_wait_for(tb_future_num* future, int64_t timeout_ms) {
    pthread_mutex_lock(&future->mutex);
    bool done = tb_future_wait_for(&future->mutex, &future->cond, &future->done, timeout_ms);
    pthread_mutex_unlock(&future->mutex);
    return done;
}

bool tb_future_i64_is_done(tb_future_i64* future) {
    bool done = false;
    pthread_mutex_lock(&future->mutex);
    done = future->done;
    pthread_mutex_unlock(&future->mutex);
    return done;
}

bool tb_future_i64_wait_for(tb_future_i64* future, int64_t timeout_ms) {
    pthread_mutex_lock(&future->mutex);
    bool done = tb_future_wait_for(&future->mutex, &future->cond, &future->done, timeout_ms);
    pthread_mutex_unlock(&future->mutex);
    return done;
}

tb_future_bool* tb_future_bool_retain(tb_future_bool* future) {
    if (future == NULL) {
        return NULL;
    }
    pthread_mutex_lock(&future->mutex);
    future->refcount += 1;
    pthread_mutex_unlock(&future->mutex);
    return future;
}

void tb_future_bool_release(tb_future_bool* future) {
    if (future == NULL) {
        return;
    }
    tb_future_bool_release_internal(future);
}

bool tb_future_bool_await(tb_future_bool* future) {
    bool result = false;
    pthread_mutex_lock(&future->mutex);
    while (!future->done) {
        pthread_cond_wait(&future->cond, &future->mutex);
    }
    if (future->failed) {
        tb_future_unlock_and_rethrow(&future->mutex, future->error);
        return result;
    }
    result = future->result;
    pthread_mutex_unlock(&future->mutex);
    return result;
}

bool tb_future_bool_is_done(tb_future_bool* future) {
    bool done = false;
    pthread_mutex_lock(&future->mutex);
    done = future->done;
    pthread_mutex_unlock(&future->mutex);
    return done;
}

bool tb_future_bool_wait_for(tb_future_bool* future, int64_t timeout_ms) {
    pthread_mutex_lock(&future->mutex);
    bool done = tb_future_wait_for(&future->mutex, &future->cond, &future->done, timeout_ms);
    pthread_mutex_unlock(&future->mutex);
    return done;
}

tb_future_string* tb_future_string_retain(tb_future_string* future) {
    if (future == NULL) {
        return NULL;
    }
    pthread_mutex_lock(&future->mutex);
    future->refcount += 1;
    pthread_mutex_unlock(&future->mutex);
    return future;
}

void tb_future_string_release(tb_future_string* future) {
    if (future == NULL) {
        return;
    }
    tb_future_string_release_internal(future);
}

char* tb_future_string_await(tb_future_string* future) {
    char* result = NULL;
    pthread_mutex_lock(&future->mutex);
    while (!future->done) {
        pthread_cond_wait(&future->cond, &future->mutex);
    }
    if (future->failed) {
        tb_future_unlock_and_rethrow(&future->mutex, future->error);
        return result;
    }
    result = future->result;
    if (result != NULL) {
        result = (char*)tb_runtime_retain(result);
    }
    pthread_mutex_unlock(&future->mutex);
    return result;
}

bool tb_future_string_is_done(tb_future_string* future) {
    bool done = false;
    pthread_mutex_lock(&future->mutex);
    done = future->done;
    pthread_mutex_unlock(&future->mutex);
    return done;
}

bool tb_future_string_wait_for(tb_future_string* future, int64_t timeout_ms) {
    pthread_mutex_lock(&future->mutex);
    bool done = tb_future_wait_for(&future->mutex, &future->cond, &future->done, timeout_ms);
    pthread_mutex_unlock(&future->mutex);
    return done;
}

tb_future_int_array* tb_future_int_array_retain(tb_future_int_array* future) {
    if (future == NULL) {
        return NULL;
    }
    pthread_mutex_lock(&future->mutex);
    future->refcount += 1;
    pthread_mutex_unlock(&future->mutex);
    return future;
}

void tb_future_int_array_release(tb_future_int_array* future) {
    if (future == NULL) {
        return;
    }
    tb_future_int_array_release_internal(future);
}

static void* tb_future_array_await_snapshot(
    tb_future_int_array* future, void* (*snapshot)(void*)) {
    pthread_mutex_lock(&future->mutex);
    while (!future->done) {
        pthread_cond_wait(&future->cond, &future->mutex);
    }
    if (future->failed) {
        tb_future_unlock_and_rethrow(&future->mutex, future->error);
        return NULL;
    }

    /* Completion publishes an immutable result. Keep it alive while copying
       without blocking other waiters or completion checks on this mutex. */
    void* source = future->result;
    future->refcount += 1;
    pthread_mutex_unlock(&future->mutex);
    void* copy = snapshot(source);
    tb_future_int_array_release_internal(future);
    return copy;
}

void* tb_future_int_array_await(tb_future_int_array* future) {
    return tb_future_array_await_snapshot(future, tb_thread_pool_int_array_snapshot);
}

bool tb_future_int_array_is_done(tb_future_int_array* future) {
    bool done = false;
    pthread_mutex_lock(&future->mutex);
    done = future->done;
    pthread_mutex_unlock(&future->mutex);
    return done;
}

bool tb_future_int_array_wait_for(tb_future_int_array* future, int64_t timeout_ms) {
    pthread_mutex_lock(&future->mutex);
    bool done = tb_future_wait_for(&future->mutex, &future->cond, &future->done, timeout_ms);
    pthread_mutex_unlock(&future->mutex);
    return done;
}

tb_future_int_array_array* tb_future_int_array_array_retain(tb_future_int_array_array* future) {
    return tb_future_int_array_retain(future);
}

void tb_future_int_array_array_release(tb_future_int_array_array* future) {
    tb_future_int_array_release(future);
}

void* tb_future_int_array_array_await(tb_future_int_array_array* future) {
    return tb_future_array_await_snapshot(future, tb_thread_pool_int_array_array_snapshot);
}

bool tb_future_int_array_array_is_done(tb_future_int_array_array* future) {
    return tb_future_int_array_is_done(future);
}

bool tb_future_int_array_array_wait_for(tb_future_int_array_array* future, int64_t timeout_ms) {
    return tb_future_int_array_wait_for(future, timeout_ms);
}

tb_future_string_array* tb_future_string_array_retain(tb_future_string_array* future) {
    return tb_future_int_array_retain(future);
}

void tb_future_string_array_release(tb_future_string_array* future) {
    tb_future_int_array_release(future);
}

void* tb_future_string_array_await(tb_future_string_array* future) {
    return tb_future_array_await_snapshot(future, tb_thread_pool_string_array_snapshot);
}

bool tb_future_string_array_is_done(tb_future_string_array* future) {
    return tb_future_int_array_is_done(future);
}

bool tb_future_string_array_wait_for(tb_future_string_array* future, int64_t timeout_ms) {
    return tb_future_int_array_wait_for(future, timeout_ms);
}

void* tb_future_bool_array_await(tb_future_int_array* future) {
    return tb_future_array_await_snapshot(future, tb_thread_pool_bool_array_snapshot);
}

void* tb_future_bool_grid_await(tb_future_int_array* future) {
    return tb_future_array_await_snapshot(future, tb_thread_pool_bool_array_array_snapshot);
}

void* tb_future_string_grid_await(tb_future_int_array* future) {
    return tb_future_array_await_snapshot(future, tb_thread_pool_string_array_array_snapshot);
}
