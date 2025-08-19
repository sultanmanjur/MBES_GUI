function fanbeam_gui(X, Y, amplitude, box, file_number, file_name, completed_file_log)
% Saves one TXT per file: file_<file_number>_boxes.txt
% Each line: <file_number>_<file_name>_<frame_number>, x1,y1,w1,h1 ; x2,y2,w2,h2
% If no boxes: <file_number>_<file_name>_<frame_number>

    total_frames  = size(amplitude, 3);
    current_frame = 1;

    % % output TXT (fresh each run)
    % txt_filename = sprintf('file_%d_boxes.txt', file_number);
    % if isfile(txt_filename), delete(txt_filename); end
    % txt_fid = fopen(txt_filename, 'a');
    % if txt_fid == -1, error('Cannot open %s for writing.', txt_filename); end

    % ---------- output TXT (fresh each run) ----------
    out_dir = fullfile(pwd, 'box_files');
    if ~exist(out_dir, 'dir'), mkdir(out_dir); end

    txt_filename = fullfile(out_dir, sprintf('file_%d_boxes.txt', file_number));
    if isfile(txt_filename), delete(txt_filename); end
    txt_fid = fopen(txt_filename, 'a');
    if txt_fid == -1, error('Cannot open %s for writing.', txt_filename); end


    % ---------- GUI ----------
    fig = uifigure('Name', sprintf('Annotate: %d | %s', file_number, file_name), ...
                   'Position', [100,100,1200,600]);

    gl = uigridlayout(fig, [2,2]); gl.RowHeight = {'1x',60}; gl.ColumnWidth = {'1x','1x'};
    ax1 = uiaxes(gl); ax1.Layout.Row = 1; ax1.Layout.Column = 1;   % fan beam
    ax2 = uiaxes(gl); ax2.Layout.Row = 1; ax2.Layout.Column = 2;   % resized

    pnl = uipanel(gl); pnl.Layout.Row = 2; pnl.Layout.Column = [1 2];
    g2  = uigridlayout(pnl, [1,6]); g2.ColumnWidth = {120,120,140,140,160,'1x'};

    btn_draw  = uibutton(g2, 'Text', 'Draw Box',         'ButtonPushedFcn', @(~,~) draw_box_callback());
    btn_undo  = uibutton(g2, 'Text', 'Undo Last',        'ButtonPushedFcn', @(~,~) undo_last_callback());
    btn_clear = uibutton(g2, 'Text', 'Clear Boxes',      'ButtonPushedFcn', @(~,~) clear_boxes_callback());
    btn_skip  = uibutton(g2, 'Text', 'Skip Frame',       'ButtonPushedFcn', @(~,~) skip_frame_callback());
    btn_save  = uibutton(g2, 'Text', 'Save Frame & Next','ButtonPushedFcn', @(~,~) save_next_callback());
    lbl       = uilabel(g2, 'Text', '', 'HorizontalAlignment','right');

    drawn_boxes = [];                  % Nx4 [x y w h] on 300x250 image
    drawn_rects = gobjects(0);

    update_frame();

    % ------- helpers -------
    function update_frame()
        cla(ax1); cla(ax2);
        delete_valid(drawn_rects); drawn_rects = gobjects(0);
        drawn_boxes = [];

        xx  = -X(:,:,current_frame);
        yy  = -Y(:,:,current_frame);
        amp =  amplitude(:,:,current_frame);

        % left: fan beam w/ original rc if present
        h1 = pcolor(ax1, xx, yy, amp); set(h1,'EdgeColor','none');
        colormap(ax1,'jet'); axis(ax1,'equal');
        title(ax1, sprintf('Fan Beam | %s | Frame %d/%d', file_name, current_frame, total_frames));
        xlabel(ax1,'Across-track (m)'); ylabel(ax1,'Range (m)');
        hold(ax1,'on');
        try
            rc = box{current_frame};
            if ~isempty(rc)
                for j=1:size(rc,1), rectangle(ax1, 'Position', rc(j,:), 'EdgeColor','r','LineWidth',1); end
            end
        catch
        end
        hold(ax1,'off');

        % right: resized image for drawing
        img = imresize(amp, [300, 250]);
        imagesc(ax2, img); colormap(ax2,'jet'); axis(ax2,'image'); colorbar(ax2);
        title(ax2, sprintf('Annotate Boxes | Frame %d/%d', current_frame, total_frames));
        xlabel(ax2,'Pixel X'); ylabel(ax2,'Pixel Y');

        lbl.Text = sprintf('File %d | %s | Frame %d of %d', file_number, file_name, current_frame, total_frames);
    end

    function draw_box_callback()
        r = drawrectangle(ax2, 'Color',[1,0,0]);
        pos = round(r.Position);     % [x y w h]
        drawn_boxes = [drawn_boxes; pos];
        drawn_rects(end+1) = r;
        lbl.Text = sprintf('Added box #%d.', size(drawn_boxes,1));
    end

    function undo_last_callback()
        if ~isempty(drawn_boxes)
            drawn_boxes(end,:) = [];
            if ~isempty(drawn_rects) && isvalid(drawn_rects(end))
                delete(drawn_rects(end)); drawn_rects(end) = [];
            end
            lbl.Text = sprintf('Undid last. Boxes: %d.', size(drawn_boxes,1));
        else
            lbl.Text = 'No boxes to undo.';
        end
    end

    function clear_boxes_callback()
        drawn_boxes = [];
        delete_valid(drawn_rects); drawn_rects = gobjects(0);
        lbl.Text = 'Cleared boxes for this frame.';
    end

    function skip_frame_callback()
        write_line(txt_fid, file_number, file_name, current_frame, []);
        next_or_finish();
    end

    function save_next_callback()
        write_line(txt_fid, file_number, file_name, current_frame, drawn_boxes);
        next_or_finish();
    end

    function next_or_finish()
        if current_frame < total_frames
            current_frame = current_frame + 1;
            update_frame();
        else
            fclose(txt_fid);
            mark_completed(completed_file_log, file_number);
            uialert(fig, sprintf('Saved all frames for %d | %s', file_number, file_name), 'Done');
            pause(0.8); if isvalid(fig), close(fig); end
        end
    end
end

% ------- local utilities (subfunctions) -------
function write_line(fid, fnum, fname, frnum, boxes)
% writes one line per frame:
% "<fnum>_<fname>_<frnum>, x1,y1,w1,h1 ; x2,y2,w2,h2"
% or if empty: "<fnum>_<fname>_<frnum>"
    idstr = sprintf('%d_%s_%d', fnum, fname, frnum);
    if isempty(boxes)
        fprintf(fid, '%s\n', idstr);
    else
        parts = strings(size(boxes,1),1);
        for k = 1:size(boxes,1)
            parts(k) = sprintf('%d,%d,%d,%d', boxes(k,1), boxes(k,2), boxes(k,3), boxes(k,4));
        end
        fprintf(fid, '%s, %s\n', idstr, strjoin(parts, ' ; '));
    end
end

function mark_completed(log_path, fnum)
    if ~isfile(log_path), fid = fopen(log_path,'w'); fclose(fid); end
    existing = string(readlines(log_path));
    if ~any(existing == string(fnum))
        fid = fopen(log_path, 'a'); fprintf(fid, '%d\n', fnum); fclose(fid);
    end
end

function delete_valid(hs)
    for ii = 1:numel(hs), if isvalid(hs(ii)), delete(hs(ii)); end, end
end
