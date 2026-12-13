begin;

do $$
declare
    v_project_id integer;
    v_task_id integer;
begin
    insert into projects (name)
    values ('Подготовка выставки')
    returning project_id into v_project_id;

    insert into project_members (project_id, user_id, role)
    values (v_project_id, 1, 'owner'), (v_project_id, 11, 'manager');

    set constraints all immediate;
    raise notice 'Проект с владельцем создан';

    begin
        insert into projects (name) values ('Проект без владельца');
        raise exception 'Ошибка теста: создан проект без владельца';
    exception when raise_exception then
        if sqlerrm <> 'У проекта должен быть владелец' then
            raise;
        end if;
        raise notice 'Создание проекта отклонено: %', sqlerrm;
    end;

    set constraints all deferred;

    update project_members set role = 'manager'
    where project_id = v_project_id and user_id = 1;

    update project_members set role = 'owner'
    where project_id = v_project_id and user_id = 11;

    set constraints all immediate;
    raise notice 'Владелец проекта изменён';

    begin
        update project_members set role = 'member'
        where project_id = v_project_id and user_id = 11;
        raise exception 'Ошибка теста: проект остался без владельца';
    exception when raise_exception then
        if sqlerrm <> 'У проекта должен быть владелец' then
            raise;
        end if;
        raise notice 'Смена роли отклонена: %', sqlerrm;
    end;

    insert into tasks (project_id, title, created_by)
    values (1, 'Проверить карточку клиента', 11)
    returning task_id into v_task_id;
    raise notice 'Менеджер создал задачу №%', v_task_id;

    begin
        insert into tasks (project_id, title, created_by)
        values (1, 'Проверить список аптек', 21);
        raise exception 'Ошибка теста: участник создал задачу';
    exception when raise_exception then
        if sqlerrm <> 'Создать задачу может только владелец или менеджер проекта' then
            raise;
        end if;
        raise notice 'Создание задачи отклонено: %', sqlerrm;
    end;

    insert into comments (task_id, user_id, content)
    values (v_task_id, 21, 'Все обязательные поля заполнены');
    raise notice 'Комментарий участника добавлен';

    begin
        insert into comments (task_id, user_id, content)
        values (v_task_id, 24, 'Проверка завершена');
        raise exception 'Ошибка теста: принят комментарий постороннего пользователя';
    exception when raise_exception then
        if sqlerrm <> 'Пользователь не входит в проект задачи' then
            raise;
        end if;
        raise notice 'Комментарий отклонён: %', sqlerrm;
    end;

    update time_entries set user_id = 23 where time_entry_id = 4;
    if not found then
        raise exception 'Не найдена запись времени №4';
    end if;
    raise notice 'Запись времени закреплена за участником проекта';

    begin
        update time_entries set user_id = 24 where time_entry_id = 4;
        raise exception 'Ошибка теста: принято время постороннего пользователя';
    exception when raise_exception then
        if sqlerrm <> 'Пользователь не входит в проект задачи' then
            raise;
        end if;
        raise notice 'Изменение записи времени отклонено: %', sqlerrm;
    end;

    update tasks set status = 'in_progress' where task_id = v_task_id;

    if not exists (
        select 1 from task_status_history
        where task_id = v_task_id and operation = 'UPDATE'
          and old_status = 'new' and new_status = 'in_progress'
    ) then
        raise exception 'Ошибка теста: смена статуса не записана в журнал';
    end if;
    raise notice 'Смена статуса записана в журнал';

    begin
        update tasks set status = 'completed' where task_id = v_task_id;
        raise exception 'Ошибка теста: задача завершена без даты';
    exception when raise_exception then
        if sqlerrm <> 'Для завершённой задачи нужна дата завершения' then
            raise;
        end if;
        raise notice 'Завершение задачи отклонено: %', sqlerrm;
    end;
end;
$$;

select task_id, operation, old_status, new_status, changed_at, changed_by
from task_status_history
order by history_id desc
limit 2;

rollback;
