create or replace function get_task_duration_days(p_task_id integer)
returns numeric(10, 2)
language plpgsql
as $$
declare
    v_status varchar(30);
    v_created_at timestamp;
    v_completed_at timestamp;
begin
    select t.status, t.created_at, t.completed_at
    into v_status, v_created_at, v_completed_at
    from tasks t
    where t.task_id = p_task_id;

    if not found then
        raise exception 'Задача с id % не найдена', p_task_id;
    end if;

    if v_status = 'cancelled' then
        return null;
    end if;

    return round(
        (extract(epoch from (coalesce(v_completed_at, current_timestamp) - v_created_at))::numeric / 86400.0),
        2
    );
end;
$$;

create or replace function get_project_time_report(
    p_project_id integer,
    p_date_from date,
    p_date_to date
)
returns table (
    member_id integer,
    member_name varchar(150),
    member_role varchar(30),
    tasks_count bigint,
    entries_count bigint,
    hours_total numeric(10, 2)
)
language plpgsql
as $$
begin
    if p_date_from is null or p_date_to is null or p_date_from > p_date_to then
        raise exception 'Некорректный период: дата начала (%) не может быть больше даты окончания (%)', p_date_from, p_date_to;
    end if;

    if not exists (select 1 from projects p where p.project_id = p_project_id) then
        raise exception 'Проект с id % не найден', p_project_id;
    end if;

    return query
    select
        u.user_id as member_id,
        u.full_name as member_name,
        pm.role as member_role,
        count(distinct te.task_id) as tasks_count,
        count(te.time_entry_id) as entries_count,
        coalesce(sum(te.hours), 0)::numeric(10, 2) as hours_total
    from project_members pm
    inner join users u on u.user_id = pm.user_id
    left join (
        select
            te_inner.time_entry_id,
            te_inner.task_id,
            te_inner.user_id,
            te_inner.hours
        from time_entries te_inner
        inner join tasks t_inner on t_inner.task_id = te_inner.task_id
        where t_inner.project_id = p_project_id
          and te_inner.work_date between p_date_from and p_date_to
    ) te on te.user_id = pm.user_id
    where pm.project_id = p_project_id
    group by u.user_id, u.full_name, pm.role
    order by 6 desc, 1 asc;
end;
$$;

create or replace function log_task_time(
    p_task_id integer,
    p_user_id integer,
    p_work_date date,
    p_hours numeric,
    p_description text default null
)
returns integer
language plpgsql
as $$
declare
    v_project_id integer;
    v_task_status varchar(30);
    v_task_created_date date;
    v_user_active boolean;
    v_entry_id integer;
begin
    if p_hours is null or p_hours <= 0 or p_hours > 24 then
        raise exception 'Количество часов должно быть больше 0 и не превышать 24 (передано: %)', p_hours;
    end if;

    if p_work_date is null then
        raise exception 'Дата работы обязательна для заполнения';
    end if;

    select t.project_id, t.status, t.created_at::date
    into v_project_id, v_task_status, v_task_created_date
    from tasks t
    where t.task_id = p_task_id;

    if not found then
        raise exception 'Задача с id % не найдена', p_task_id;
    end if;

    if v_task_status in ('completed', 'cancelled') then
        raise exception 'Нельзя списать время: задача % уже имеет статус "%"', p_task_id, v_task_status;
    end if;

    if p_work_date < v_task_created_date then
        raise exception 'Дата работы (%) не может быть раньше даты создания задачи (%)', p_work_date, v_task_created_date;
    end if;

    select u.is_active
    into v_user_active
    from users u
    where u.user_id = p_user_id;

    if not found then
        raise exception 'Пользователь с id % не найден', p_user_id;
    end if;

    if not v_user_active then
        raise exception 'Пользователь с id % деактивирован и не может списывать время', p_user_id;
    end if;

    if not exists (
        select 1
        from project_members pm
        where pm.project_id = v_project_id
          and pm.user_id = p_user_id
    ) then
        raise exception 'Пользователь с id % не является участником проекта %', p_user_id, v_project_id;
    end if;

    insert into time_entries (task_id, user_id, work_date, hours, description)
    values (p_task_id, p_user_id, p_work_date, p_hours, p_description)
    returning time_entry_id into v_entry_id;

    if v_task_status = 'new' then
        update tasks
        set status = 'in_progress'
        where task_id = p_task_id;
    end if;

    return v_entry_id;
end;
$$;
