begin;

create table task_status_history (
    history_id integer generated always as identity primary key,
    task_id integer not null,
    operation varchar(10) not null,
    old_status varchar(30),
    new_status varchar(30),
    changed_at timestamp default current_timestamp not null,
    changed_by text default current_user not null
);

create or replace function check_task_creator()
returns trigger
as $$
begin
    if not exists (
        select 1
        from project_members
        where project_id = new.project_id
          and user_id = new.created_by
          and role in ('owner', 'manager')
    ) then
        raise exception 'Создать задачу может только владелец или менеджер проекта';
    end if;

    return new;
end;
$$ language plpgsql;

create trigger trg_task_creator
before insert or update of project_id, created_by on tasks
for each row
execute function check_task_creator();

create or replace function check_task_member()
returns trigger
as $$
begin
    if not exists (
        select 1
        from tasks t
        join project_members pm on pm.project_id = t.project_id
        where t.task_id = new.task_id
          and pm.user_id = new.user_id
    ) then
        raise exception 'Пользователь не входит в проект задачи';
    end if;

    return new;
end;
$$ language plpgsql;

create trigger trg_comment_member
before insert or update on comments
for each row
execute function check_task_member();

create trigger trg_time_member
before insert or update on time_entries
for each row
execute function check_task_member();

create or replace function log_task_status()
returns trigger
as $$
begin
    if tg_op = 'DELETE' then
        insert into task_status_history (task_id, operation, old_status)
        values (old.task_id, tg_op, old.status);

        return old;
    end if;

    if new.status = 'completed' and new.completed_at is null then
        raise exception 'Для завершённой задачи нужна дата завершения';
    end if;

    if new.status <> 'completed' and new.completed_at is not null then
        raise exception 'Дата завершения допустима только для завершённой задачи';
    end if;

    if tg_op = 'INSERT' then
        insert into task_status_history (task_id, operation, new_status)
        values (new.task_id, tg_op, new.status);
    elsif old.status is distinct from new.status then
        insert into task_status_history (task_id, operation, old_status, new_status)
        values (new.task_id, tg_op, old.status, new.status);
    end if;

    return new;
end;
$$ language plpgsql;

create trigger trg_task_status
after insert or update or delete on tasks
for each row
execute function log_task_status();

create or replace function check_project_owner()
returns trigger
as $$
declare
    v_project_id integer;
begin
    if tg_table_name = 'projects' then
        v_project_id := new.project_id;
    else
        v_project_id := old.project_id;
    end if;

    if exists (select 1 from projects where project_id = v_project_id)
       and not exists (
           select 1
           from project_members
           where project_id = v_project_id and role = 'owner'
       ) then
        raise exception 'У проекта должен быть владелец';
    end if;

    return null;
end;
$$ language plpgsql;

create constraint trigger trg_project_owner
after insert or update of project_id on projects
deferrable initially deferred
for each row
execute function check_project_owner();

create constraint trigger trg_owner_change
after update or delete on project_members
deferrable initially deferred
for each row
when (old.role = 'owner')
execute function check_project_owner();

commit;
