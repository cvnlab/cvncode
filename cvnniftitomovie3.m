function cvnniftitomovie3(nifti0,mov0,framerate,rots,flips,reorder,specialdrop,crf,vfflag,rngmode,imfun,bannerheight,specialprefix,drawtextargs,wantsquare)

% function cvnniftitomovie3(nifti0,mov0,framerate,rots,flips,reorder,specialdrop,crf,vfflag,rngmode,imfun,bannerheight,specialprefix,drawtextargs,wantsquare)
%
% <nifti0> is a wildcard matching one or more 4D NIFTI files (or DICOM directories).
%   Alternatively, can be the data directly like X x Y x Z x T or a cell vector of 
%   things like that.
% <mov0> is the .mp4 movie file to write, e.g. 'output.mp4'
% <framerate> is the desired number of frames per second.
% <rots> (optional) is 3-element vector with number of CCW rotations
%   to perform for each view. Default: [0 0 0].
% <flips> (optional) is 3-element vector with whether to left-right
%   flip each view (after the <rots> are dealt with). Default: [0 0 0].
% <reorder> (optional) is new permutation order for the three slice views.
%   Default: [1 2 3] (i.e. do nothing).
% <specialdrop> (optional) is number of trailing volumes to drop at the end
%   of each run after loading it in. Default: 0.
% <crf> (optional) controls the movie compression. The scale is 1-51
%   where 1 is very low compression, 23 is default, and 51 is high compression.
%   Default: 18.
% <vfflag> (optional) specifies options for the ffmpeg -vf flag.
%   Default: 'pad=ceil(iw/2)*2:ceil(ih/2)*2'.
% <rngmode> (optional) is
%   0 means the standard color range case (use the first volume of the first run). 
%   1 means set the color range independently for each run (using the first volume).
%   {[MIN MAX] CMAP} means use the specified range and colormap.
%   Default: 0.
% <imfun> (optional) is a function that performs a last-minute adjustment to the
%   final prepared image (prior to the addition of the banner). For example, 
%   @(x) imresize(x,2,'nearest'). Default is [] which means no adjustment.
% <bannerheight> (optional) is number of pixels for the height of the banner.
%   Default: 50. If 0, this means to do not create a banner. If negative,
%   this is a special case that means to overlap the movie content with the banner
%   instead of prepending on the top.
% <specialprefix> (optional) is a cell vector of strings, with length equal to
%   the number of input runs. These strings are used as prefixes for a text banner.
%   Default is [] which means things like "Run 01/10". Special case is a string
%   (e.g. 'ABC') which is used instead of 'Run' in the default case.
% <drawtextargs> (optional) is a cell vector of arguments to drawtext.m. Leave the
%   8th input as [], as we will override that. This input must be specified if
%   a banner is to be made. Default: {0,0,0,'Helvetica',.25,[1 1 1],[0 0 0],[]}
% <wantsquare> (optional) is whether to place a white square (10-pixel wide) 
%   at the upper left for the first volume in each run (to help distinguish runs 
%   from each other). Default: 1.
%
% Create output.mp4 file. We visualize the middle slice along each 
% of the three dimensions, and show every volume in every run.
%
% The range used is set by the 0.5 and 99.5th percentile of the values
% in the first volume of the first run. 
% 
% Note that we require ffmpeg to create the .mp4 file.
%
% Hints:
% - To match ITK-SNAP default views, the following are suggested:
%
%   if the volume is ARI (first voxel),
%     <rots> = [0 1 1], <flips> = [], <reorder> = [],
%   if the volume is LPI (first voxel),
%     <rots> = [1 1 1], <flips> = [1 1 1], <reorder> = [1 3 2]
%   if the volume is RPI (first voxel),
%     <rots> = [1 1 1], <flips> = [0 0 1], <reorder> = [1 3 2]
%
% Example:
% nsd_savenifti(randn(50,50,30,100),[1 1 1],'test1.nii.gz');
% nsd_savenifti(randn(50,50,30,100),[1 1 1],'test2.nii.gz');
% cvnniftitomovie3('test*.nii.gz','test.mp4',30);

% internal constants
magicfps = 120;

% inputs
if ~exist('rots','var') || isempty(rots)
  rots = [0 0 0];
end
if ~exist('flips','var') || isempty(flips)
  flips = [0 0 0];
end
if ~exist('reorder','var') || isempty(reorder)
  reorder = [1 2 3];
end
if ~exist('specialdrop','var') || isempty(specialdrop)
  specialdrop = 0;
end
if ~exist('crf','var') || isempty(crf)
  crf = 18;
end
if ~exist('vfflag','var') || isempty(vfflag)
  vfflag = 'pad=ceil(iw/2)*2:ceil(ih/2)*2';
end
if ~exist('rngmode','var') || isempty(rngmode)
  rngmode = 0;
end
if ~exist('imfun','var') || isempty(imfun)
  imfun = [];
end
if ~exist('bannerheight','var') || isempty(bannerheight)
  bannerheight = 50;
end
if ~exist('specialprefix','var') || isempty(specialprefix)
  specialprefix = [];
end
if ~exist('drawtextargs','var') || isempty(drawtextargs)
  drawtextargs = {0,0,0,'Helvetica',.25,[1 1 1],[0 0 0],[]};
end
if ~exist('wantsquare','var') || isempty(wantsquare)
  wantsquare = 1;
end

% make a temporary directory
temp0 = tempname;
mkdirquiet(temp0);

% delete the movie file if it exists
delete(mov0);

% calc
isalreadydata = isnumeric(nifti0) || (iscell(nifti0) && isnumeric(nifti0{1}));  % is nifti0 already the data?

% match the NIFTI files
if isalreadydata
  if ~iscell(nifti0)
    nifti0 = {nifti0};
  end
  numruns = length(nifti0);
else
  runs = matchfiles(nifti0);
  numruns = length(runs);
  assert(numruns >= 1,'no runs were found!');
end

% figure prep
if bannerheight ~= 0
  fig = figure;
  setfigurepos(fig,[0 0 1000 abs(bannerheight)*1.2]);
  axis off;
  set(gca,'Position',[0 0 1 1]);
end

% deal with default run labels
if bannerheight ~= 0 && (isempty(specialprefix) || ischar(specialprefix))
  if ischar(specialprefix)
    label0 = specialprefix;
  else
    label0 = 'Run';
  end
  specialprefix = {};
  for zz=1:numruns
    numdigits = floor(log10(numruns))+1;
    fstr = ['%0' num2str(numdigits) 'd'];
    specialprefix{zz} = sprintf([label0 ' ' fstr '/' fstr],zz,numruns);
  end
end

% check
if bannerheight ~= 0
  assert(numruns == length(specialprefix));
end

% do it
cnt = 1;
for zz=1:numruns

  % load data
  if isalreadydata
    data = nifti0{zz};
  else
    if exist(runs{zz},'dir')  % DICOM dir?
      data = dicomloaddir(runs{zz});
      assert(length(data)==1);
      data = data{1};
    else
      data = getfield(load_untouch_nii(runs{zz}),'img');  % note: no slope/intercept adjustment!!
    end
  end
  
  % drop?
  if ~isequal(specialdrop,0)
    data = data(:,:,:,1:end-specialdrop);
  end

  % determine rng
  if (isequal(rngmode,0) && zz==1) || isequal(rngmode,1)
    rng = prctile(flatten(double(data(:,:,:,1))),[.5 99.5]);
    cmap0 = gray(256);
    mx = max(sizefull(data,3));  % what is the largest of all three dimensions?
  elseif iscell(rngmode)
    rng = rngmode{1};
    cmap0 = rngmode{2};
    mx = max(sizefull(data,3));
  end

  % prepare flip functions
  if flips(1)
    flip1 = @(x) flipdim(x,2);
  else
    flip1 = @(x) x;
  end
  if flips(2)
    flip2 = @(x) flipdim(x,2);
  else
    flip2 = @(x) x;
  end
  if flips(3)
    flip3 = @(x) flipdim(x,2);
  else
    flip3 = @(x) x;
  end

  % write each volume
  for p=1:size(data,4)
    numdigits = floor(log10(size(data,4)))+1;
    
    % create 2D images
    im1 = placematrix(rng(1)*ones(mx,mx),flip1(rotatematrix(data(:,:,round(end/2),p),          1,2,rots(1))),[1 1]);
    im2 = placematrix(rng(1)*ones(mx,mx),flip2(rotatematrix(squish(data(:,round(end/2),:,p),2),1,2,rots(2))),[1 1]);
    im3 = placematrix(rng(1)*ones(mx,mx),flip3(rotatematrix(squish(data(round(end/2),:,:,p),2),1,2,rots(3))),[1 1]);

    % deal with reorder
    im = cat(3,im1,im2,im3);
    im = im(:,:,reorder);
    
    % make a single montage image
    im = cat(2,im(:,:,1),im(:,:,2),im(:,:,3));

    % put square    
    if p==1 && wantsquare
      im(1:10,1:10) = rng(2);
    end

    % construct image
    im = uint8(255*cmaplookup(im,rng(1),rng(2),[],cmap0));
    if ~isempty(imfun)
      im = imfun(im);
    end
    ncol = size(im,2);

    % add banner
    if bannerheight ~= 0
      drawtextargs0 = drawtextargs;
      fstr = ['%0' num2str(numdigits) 'd'];
      if size(data,4)==1
        drawtextargs0{8} = [specialprefix{zz}];
      else
        drawtextargs0{8} = [specialprefix{zz} sprintf([', Volume ' fstr '/' fstr],p,size(data,4))];
      end
      if cnt==1
        h = drawtext(drawtextargs0{:});
      else
        set(h,'String',drawtextargs0{8});
      end
      a1 = getframe(gcf);  % a1.cdata is R x C x 3, uint8
      if cnt==1
        drawnow; pause(1);
        a1 = getframe(gcf);
      end
      banner = placematrix(zeros(abs(bannerheight),ncol,3,'uint8'),a1.cdata);
      if bannerheight > 0
        im = cat(1,banner,im);
      else
        im = placematrix(im,banner,[1 1]);
      end
    end

    % write png file
    %imwrite(uint8(255*makeimagestack(im,rng)),gray(256),sprintf('%s/image%09d.png',temp0,cnt));
    imwrite(im,sprintf('%s/image%09d.png',temp0,cnt));
    assert(cnt <= 999999999);

    % increment
    cnt = cnt + 1;

  end

end

% figure clean up
if bannerheight ~= 0
  close(fig);
end

% create a movie from image files
vfflagtext = '';
if ~isempty(vfflag)
  vfflagtext = sprintf('-vf "%s"',vfflag);
end
unix_wrapper(sprintf('ffmpeg -framerate %d -pattern_type glob -i ''%s/image*.png'' -crf %d -c:v libx264 -pix_fmt yuv420p %s %s',framerate,temp0,crf,vfflagtext,mov0));

% clean up
rmdirquiet(temp0);




% % make a special 120 frames, 1-s version
% if cnt-1 >= 1
%   extractix = round(linspace(1,cnt-1,magicfps));
%   for p=1:length(extractix)
%     assert(copyfile(sprintf('%s/image%09d.png',temp0,extractix(p)),sprintf('%s/image%09d.png',temp1,p)));
%   end
%   unix_wrapper(sprintf('ffmpeg -framerate %d -pattern_type glob -i ''%s/image*.png'' -crf %d -c:v libx264 -pix_fmt yuv420p %s %s',magicfps,temp1,crf,vfflagtext,mov1));
% end
