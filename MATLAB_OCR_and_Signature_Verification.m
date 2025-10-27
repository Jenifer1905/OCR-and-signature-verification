function MATLAB_OCR_and_Signature_Verification

    fig = uifigure('Name','OCR & Signature Verification','Position',[200 200 1000 600]);

    % Panels
    imgPanel = uipanel(fig,'Title','Document / Signature Preview','Position',[10 160 680 430]);
    controlsPanel = uipanel(fig,'Title','Controls','Position',[700 160 290 430]);
    outputPanel = uipanel(fig,'Title','Output / Logs','Position',[10 10 980 140]);

    ax = uiaxes(imgPanel,'Position',[10 10 660 390]);
    axis(ax,'off');

    % Controls
    uilabel(controlsPanel,'Text','Quick Load from /images Folder:','Position',[20 385 250 22],'FontWeight','bold');
    uibutton(controlsPanel,'Text','Load OCR Image','Position',[20 350 120 30],...
        'ButtonPushedFcn',@(btn,event) autoLoadImage('ocrdoc.jpg',ax));
    uibutton(controlsPanel,'Text','Load Ref (sign1)','Position',[160 350 120 30],...
        'ButtonPushedFcn',@(btn,event) autoLoadRef('sign1.jpg',ax));
    uibutton(controlsPanel,'Text','Load Query (sign2)','Position',[20 310 120 30],...
        'ButtonPushedFcn',@(btn,event) autoLoadQuery('sign2.jpg',ax));

    btnOCR = uibutton(controlsPanel,'Text','Run OCR','Position',[160 310 120 30],...
        'ButtonPushedFcn',@(btn,event) runOCR(btn,ax));
    btnVerify = uibutton(controlsPanel,'Text','Verify Signature','Position',[20 260 260 30],...
        'ButtonPushedFcn',@(btn,event) verifySignatures(btn));

    % Verification options
    lblMethod = uilabel(controlsPanel,'Text','Method:','Position',[20 210 100 22]);
    ddMethod = uidropdown(controlsPanel,'Items',{'SSIM','Normalized-Cross-Corr','SURF-Feature-Match'},...
        'Position',[100 210 180 22]);
    lblThreshold = uilabel(controlsPanel,'Text','Threshold:','Position',[20 170 100 22]);
    edtThresh = uieditfield(controlsPanel,'numeric','Value',0.7,'Position',[100 170 180 22]);

    % Output area
    txtOut = uitextarea(outputPanel,'Position',[10 10 960 120],'Editable','off');

    % App data
    app.img = [];
    app.refSig = [];
    app.querySig = [];
    app.ax = ax;
    app.txtOut = txtOut;
    app.ddMethod = ddMethod;
    app.edtThresh = edtThresh;
    guidata(fig,app);

    % -------- Functions --------
    function autoLoadImage(fname,ax)
        path = fullfile(pwd,'images',fname);
        if ~isfile(path)
            appendLog(['File not found: ' path]); return;
        end
        I = imread(path);
        app = guidata(fig);
        app.img = I;
        guidata(fig,app);
        imshow(I,'Parent',ax); title(ax,'OCR Document');
        appendLog(['Loaded OCR document: ' fname]);
    end

    function autoLoadRef(fname,ax)
        path = fullfile(pwd,'images',fname);
        if ~isfile(path)
            appendLog(['File not found: ' path]); return;
        end
        I = imread(path);
        app = guidata(fig);
        app.refSig = I;
        guidata(fig,app);
        imshow(I,'Parent',ax); title(ax,'Reference Signature');
        appendLog(['Loaded reference signature: ' fname]);
    end

    function autoLoadQuery(fname,ax)
        path = fullfile(pwd,'images',fname);
        if ~isfile(path)
            appendLog(['File not found: ' path]); return;
        end
        I = imread(path);
        app = guidata(fig);
        app.querySig = I;
        guidata(fig,app);
        imshow(I,'Parent',ax); title(ax,'Query Signature');
        appendLog(['Loaded query signature: ' fname]);
    end

    function runOCR(~,ax)
        app = guidata(fig);
        if isempty(app.img)
            appendLog('No OCR image loaded.'); return;
        end
        I = app.img;
        if size(I,3)==3, Igray = rgb2gray(I); else Igray = I; end
        Iadj = imadjust(Igray);
        try
            results = ocr(Iadj);
            textOut = strtrim(results.Text);
            appendLog('OCR Result:');
            appendLog(textOut);
            imshow(I,'Parent',ax); hold(ax,'on');
            bboxes = results.WordBoundingBoxes;
            for k=1:size(bboxes,1)
                rectangle(ax,'Position',bboxes(k,:),'EdgeColor','g','LineWidth',1);
            end
            hold(ax,'off');
            title(ax,'OCR - Recognized Words (green)');
        catch ME
            appendLog(['OCR failed: ' ME.message]);
        end
    end

    function verifySignatures(~)
        app = guidata(fig);
        if isempty(app.refSig) || isempty(app.querySig)
            appendLog('Load both reference and query signatures first.');
            return;
        end
        method = app.ddMethod.Value;
        thresh = app.edtThresh.Value;

        ref = preprocessSig(app.refSig);
        qry = preprocessSig(app.querySig);

        switch method
            case 'SSIM'
                try
                    score = ssim(ref,qry);
                catch
                    qry2 = imresize(qry,size(ref));
                    score = ssim(ref,qry2);
                end
                appendLog(sprintf('SSIM score: %.4f',score));
                decision = score >= thresh;
            case 'Normalized-Cross-Corr'
                qry2 = imresize(qry,size(ref));
                c = normxcorr2(qry2,ref);
                score = max(c(:));
                appendLog(sprintf('NCC score: %.4f',score));
                decision = score >= thresh;
            case 'SURF-Feature-Match'
                refPts = detectSURFFeatures(ref);
                qryPts = detectSURFFeatures(qry);
                [refFeatures,refValidPts] = extractFeatures(ref,refPts);
                [qryFeatures,qryValidPts] = extractFeatures(qry,qryPts);
                pairs = matchFeatures(refFeatures,qryFeatures);
                score = size(pairs,1)/max(size(refPts,1),1);
                appendLog(sprintf('Matched SURF points ratio: %.4f',score));
                decision = score >= thresh;
            otherwise
                appendLog('Unknown method selected.');
                return;
        end

        if decision
            appendLog('✅ Signatures Match (similar)');
        else
            appendLog('❌ Signatures Do NOT Match');
        end
    end

    function out = preprocessSig(I)
        if size(I,3)==3, I = rgb2gray(I); end
        I = imresize(I,[256 256]);
        I = imbinarize(I);
        out = imcomplement(I); % dark signature on white bg
    end

    function appendLog(msg)
        app = guidata(fig);
        app.txtOut.Value = [app.txtOut.Value; {msg}];
        drawnow;
    end
end
