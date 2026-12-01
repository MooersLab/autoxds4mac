import os,copy,math,StringIO
from scitbx import matrix
from cctbx import sgtbx
from labelit.dptbx import mosflm
from labelit.command_line.mosflm_script import CommandScriptUniversal,starting_model_for_integration

class CommandScriptUniversalXDS(CommandScriptUniversal):

  def xparm_text(self,solution):
    setting = [setting for setting in self.SS.settings
               if setting['counter']==solution][0]
    lst = mosflm.first_frame_newmat(setting['orient'],self.AI.wavelength,self.INFO)
    try:
      procstart = min(self.INFO['best_integration']['integration']['osc_start'].keys())
      procend = max(self.INFO['best_integration']['integration']['osc_start'].keys())
      phistart = float(self.INFO['best_integration']['integration']['osc_start'][procstart])
    except:
      procstart = min(self.INFO['osc_start'].keys())
      procend = max(self.INFO['osc_start'].keys())
      phistart = float(self.INFO['osc_start'][procstart])

    #transformation from the Rossmann to XDS coordinate systems
    UNI = matrix.sqr((0,1,0,1,0,0,0,0,-1))
    rotation_ax = self.INFO['endstation'].rotation_axis()
    xds_rot_ax = UNI*matrix.col(rotation_ax)

    IO = StringIO.StringIO()
    print >>IO,"%6d%12.6f%12.6f%12.6f%12.6f%12.6f"%(
          procstart,0.0,float(self.INFO['deltaphi']),
          xds_rot_ax[0],xds_rot_ax[1],xds_rot_ax[2])

    rossmann_beam = matrix.col((0,0,-1))
    xds_beam = UNI*rossmann_beam

    print >>IO,"%15.6f%15.6f%15.6f%15.6f"%(self.AI.wavelength,xds_beam[0],xds_beam[1],xds_beam[2])

    print >>IO,"%10d%10d%10.5f%10.5f"%(int(self.INFO['size1']),int(self.INFO['size2']),
                      float(self.INFO['pixel_size']),float(self.INFO['pixel_size']))

    print >>IO,"%15.6f%15.6f%15.6f"%(float(self.INFO['labelit_distance']),
          float(self.INFO['labelit_y'])/float(self.INFO['pixel_size']),
          float(self.INFO['labelit_x'])/float(self.INFO['pixel_size'])
          )

    print >>IO,"%15.6f%15.6f%15.6f"%(1,0,0)
    print >>IO,"%15.6f%15.6f%15.6f"%(0,1,0)
    print >>IO,"%15.6f%15.6f%15.6f"%(0,0,1)

    #special treatment of symmetry added to support labelit.compatible_index
    # Implement a "clever" trick to deduce whether indexing used a compatible reference
    if "-x,-y,-z" in [str(symop) for symop in setting['best_subsym'].space_group()]:
      # old behavior (Laue representative) is triggered if the best_subsym has an inversion
      #   Obviously, the underlying assumptions break down if the macromolecule really has an inversion center
      symmetry_label = self.SS.symprior.basic_representative(setting['bravais'])
    else:
      # new behavior, compatible space group is already known and recorded in the "best_subsym" item
      symmetry_label = setting['best_subsym'].space_group().type().lookup_symbol()

    sgi = sgtbx.space_group_info(symmetry_label)

    print >>IO,"%10d%10.3f%10.3f%10.3f%10.3f%10.3f%10.3f"%tuple(
     [sgi.type().number()]+list(setting["orient"].unit_cell().parameters()))
    phistart*(math.pi/180.)
    OR = setting["orient"].rotate_thru(rotation_ax, phistart*(math.pi/180.))
    matRossmann = OR.direct_matrix()
    matXDS = (UNI * matrix.sqr(matRossmann).transpose()).transpose()
    print >>IO,"%15.6f%15.6f%15.6f"%(matXDS[0],matXDS[1],matXDS[2])
    print >>IO,"%15.6f%15.6f%15.6f"%(matXDS[3],matXDS[4],matXDS[5])
    print >>IO,"%15.6f%15.6f%15.6f"%(matXDS[6],matXDS[7],matXDS[8])

    return IO.getvalue()

def xparm_text(directory,solution):
  C = CommandScriptUniversalXDS(directory)
  outputter = C.xparm_text(solution)
  return outputter

if __name__=='__main__':
  try:
    import sys
    solution = int(sys.argv[1])
    text = xparm_text('.',solution)
    filename = 'XPARM.XDS'
    g = open(filename,'w')
    g.write(text)
    g.close()
    os.chmod(filename,os.stat(filename)[0] | 0100)
  except:
    #import traceback;traceback.print_exc()
    print """
Usage: labelit.python xds_xparm.py <Bravais solution number>
Synopsis: create an XPARM.XDS file, with the dataset pre-indexed
          in a particular Bravais setting chosen from the list below:
"""
    try:
      from labelit.command_line.stats_index import SummaryPrinter
      SummaryPrinter().show()
    except:
      print "...No indexing solutions available in current directory"
