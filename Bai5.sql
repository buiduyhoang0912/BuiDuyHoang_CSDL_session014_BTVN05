use RikkeiClinic;

/**
 * - Cách làm: Chia làm 2 file (Procedure). 1 thằng chuyên đi tìm giường, 1 thằng quản lý chung.
 * - Giao tiếp: Thằng Master gọi thằng Sub, thằng Sub trả về mã giường qua biến OUT. 
 * - Nếu thằng Sub bảo "hết giường" (trả về NULL) thì thằng Master hủy hết lệnh trước đó (Rollback).
 * - Các chốt chặn: 
 *    1. Check khoa có thực không?
 *    2. Check bệnh nhân có đang nằm viện ở đâu chưa? (Tránh 1 người nằm 2 giường).
 *    3. Check kho giường của khoa đó còn trống không.
 * - Chốt hạ: Chỉ khi có giường + tạo được lịch khám thì mới "Commit" để lưu vào máy.
 */

delimiter //

-- PROC PHỤ: TÌM GIƯỜNG
create procedure proc_find_available_bed(
    in p_dept_id int,
    out p_bed_id int
)
begin
    set p_bed_id = null;
    select bed_id into p_bed_id
    from beds
    where dept_id = p_dept_id and patient_id is null
    limit 1;
end //

-- PROC CHÍNH: XỬ LÝ NHẬP VIỆN
create procedure proc_emergency_admission(
    in p_patient_id int,
    in p_doctor_id int,
    in p_dept_id int,
    out p_status_message varchar(255)
)
begin
    declare v_bed_id int;
    declare v_is_staying int;
    declare v_dept_exists int;
    declare v_next_id int;

    declare exit handler for sqlexception
    begin
        rollback;
        set p_status_message = 'Error: System error, rollback performed.';
    end;
    start transaction;
    select count(*) into v_dept_exists from departments where dept_id = p_dept_id;
    if v_dept_exists = 0 then
        set p_status_message = 'Error: Department not found.';
        rollback;
    else
        select count(*) into v_is_staying from beds where patient_id = p_patient_id;
        if v_is_staying > 0 then
            set p_status_message = 'Rejected: Patient is already staying.';
            rollback;
        else
            call proc_find_available_bed(p_dept_id, v_bed_id);

            if v_bed_id is null then
                set p_status_message = 'Rejected: No available beds.';
                rollback;
            else
                select coalesce(max(appointment_id), 0) + 1 into v_next_id from appointments;
                
                insert into appointments (appointment_id, patient_id, doctor_id, appointment_date, status)
                values (v_next_id, p_patient_id, p_doctor_id, now(), 'Pending');

                update beds 
                set patient_id = p_patient_id 
                where bed_id = v_bed_id;
                commit;
                set p_status_message = 'Success: Admission completed.';
            end if;
        end if;
    end if;
end //

delimiter ;

-- TEST CASES
set @msg = '';

-- 1. Ngon lành
call proc_emergency_admission(3, 101, 2, @msg);
select @msg;

-- 2. Bệnh nhân đang nằm viện rồi (đã test ở case 1)
call proc_emergency_admission(3, 101, 1, @msg);
select @msg;

-- 3. Khoa ảo
call proc_emergency_admission(2, 101, 999, @msg);
select @msg;

-- 4. Hết giường (Thử khoa ICU của bệnh nhân 2)
call proc_emergency_admission(1, 102, 3, @msg);
select @msg;